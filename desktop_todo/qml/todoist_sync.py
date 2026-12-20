"""Single-request Todoist worker. The UI owns the local file and commits each result.

Pull and push are separate so the UI can persist the outgoing batch and its
idempotency key before a network write. No bearer tokens travel in argv or JSON
on disk. Only the private Desktop Todo project is eligible for writes.
"""
from __future__ import annotations

import http.client
import json
import re
import shutil
import subprocess
import sys
import uuid
from datetime import datetime
from urllib.parse import urlencode

PROJECT = "Desktop Todo"
API = "api.todoist.com"
MAX_RESPONSE = 32 * 1024 * 1024


class Problem(Exception):
    def __init__(self, message, *, retry=False, delay=0):
        super().__init__(message)
        self.retry = retry
        self.delay = delay


def secret(operation, profile, account, token=""):
    """Use the Linux Secret Service. A session-only connection needs no backend."""
    tool = shutil.which("secret-tool") if sys.platform.startswith("linux") else None
    if not tool:
        raise Problem("Keyring unavailable. Connect with Remember turned off.")
    command = [tool, operation]
    if operation == "store":
        command.append("--label=Desktop Todo · Todoist")
    command += ["application", "desktop-todo", "profile", profile, "account", account]
    try:
        result = subprocess.run(command, input=token.encode(), capture_output=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        raise Problem("Unlock your keyring or use a session-only connection.") from None
    if result.returncode:
        raise Problem("Keyring unavailable. Unlock it or reconnect for this session.")
    return result.stdout.decode().strip() if operation == "lookup" else ""


class Client:
    def __init__(self, token):
        if not token or not token.isascii() or any(c.isspace() or not c.isprintable() for c in token):
            raise Problem("Enter your Todoist API token.")
        self.token = token

    def call(self, **params):
        # No redirects. Never log the response body, token or task contents.
        body = urlencode({k: v if isinstance(v, str) else json.dumps(v, separators=(",", ":"))
                          for k, v in params.items()})
        conn = http.client.HTTPSConnection(API, timeout=18)
        try:
            conn.request("POST", "/api/v1/sync", body, {
                "Content-Type": "application/x-www-form-urlencoded",
                "Authorization": "Bearer " + self.token,
                "User-Agent": "DesktopTodo/1.3",
            })
            response = conn.getresponse()
            status = response.status
            if status in (401, 403):
                raise Problem("Todoist rejected access. Reconnect with a valid API token.")
            if status == 429:
                delay = response.getheader("Retry-After", "")
                raise Problem("Todoist is busy. Waiting to retry.", retry=True,
                              delay=max(60, int(delay) if delay.isdigit() else 60))
            if status >= 500 or status == 408:
                raise Problem("Todoist unavailable. Changes are saved locally.", retry=True)
            if status != 200:
                raise Problem(f"Todoist returned HTTP {status}. Check your connection settings.")
            raw = response.read(MAX_RESPONSE + 1)
            if len(raw) > MAX_RESPONSE:
                raise Problem("The Todoist response was too large. No local tasks changed.")
            data = json.loads(raw)
            if not isinstance(data, dict) or data.get("error"):
                raise Problem("Todoist could not complete this request.")
            return data
        finally:
            conn.close()

    def read(self, cursor="*"):
        return self.call(sync_token=cursor, resource_types=["user", "projects", "items"])

    def write(self, commands):
        return self.call(commands=commands)


def private(project):
    return not (project.get("shared") or project.get("is_shared") or project.get("workspace_id")
                or project.get("public_access") or project.get("is_deleted") or project.get("is_archived")
                or project.get("inbox_project") or project.get("is_frozen")
                or (project.get("access") or {}).get("visibility") in ("public", "team"))


def inspect(data, state):
    """Resolve by exact name only at setup. Pin both account and project IDs thereafter."""
    user = data.get("user") or {}
    account = str(user.get("id") or "")
    if not account or not isinstance(data.get("items"), list) or not isinstance(data.get("projects"), list):
        raise Problem("Incomplete Todoist account data. Try again.")
    if state and account != state["account"]:
        raise Problem("This list is linked to a different Todoist account.")
    projects = [p for p in data["projects"] if str(p["id"]) == state["project"]] if state else [
        p for p in data["projects"] if p.get("name") == PROJECT and not p.get("is_deleted")]
    if len(projects) > 1:
        raise Problem("Multiple Desktop Todo projects found. Give them unique names first.")
    if (state and not projects) or (projects and not private(projects[0])):
        raise Problem("Desktop Todo must be an active, private personal project.")
    pid = str(projects[0]["id"]) if projects else ""
    count = sum(1 for t in data["items"] if pid and str(t.get("project_id")) == pid
                and not t.get("is_deleted") and not t.get("checked"))
    return {"account": account, "project": pid, "name": projects[0]["name"] if pid else PROJECT,
            "user": user.get("full_name") or "Todoist", "count": count}


def create_project(client, account):
    temp = str(uuid.uuid5(uuid.NAMESPACE_URL, "desktop-todo/project/" + account))
    key = str(uuid.uuid5(uuid.UUID(temp), "create"))
    result = client.write([{"type": "project_add", "args": {"name": PROJECT},
                            "uuid": key, "temp_id": temp}])
    project = result.get("temp_id_mapping", {}).get(temp)
    if result.get("sync_status", {}).get(key) != "ok" or not project:
        raise Problem("Could not create the project. Check your Todoist project limit.")
    return str(project)


def remote_fields(item):
    due = item.get("due") or {}
    value = due.get("date", "")
    if value:
        date = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if date.tzinfo:
            date = date.astimezone()
        value = date.strftime("%Y-%m-%d %H:%M" if "T" in value else "%Y-%m-%d")
    cadence = ""
    if due.get("is_recurring"):
        rule = due.get("string", "").lower()
        if re.match(r"^(daily|every day)(?: at |$)", rule):
            cadence = "daily"
        elif re.match(r"^(weekly|every (week|monday|tuesday|wednesday|thursday|friday|saturday|sunday))(?: at |$)", rule):
            cadence = "weekly"
    if not isinstance(item.get("content"), str) or not item["content"].strip():
        raise Problem("Todoist returned a task without a title. No tasks changed.")
    return {"title": item["content"], "starred": item.get("priority", 1) == 4,
            "done": bool(item.get("checked")), "due": value, "repeat": cadence}


def local_fields(task):
    # A completed local routine sleeps until the next occurrence. Todoist advances it immediately.
    return {"title": task["title"], "starred": bool(task.get("starred")),
            "done": bool(task["done"] and not task.get("resume")),
            "due": task.get("resume") or task.get("due", ""), "repeat": task.get("repeat", "")}


def due_payload(fields):
    value = fields["due"]
    if not value:
        return None
    day, _, clock = value.partition(" ")
    if fields["repeat"]:
        rule = "every day" if fields["repeat"] == "daily" else "every week"
        if clock:
            rule += " at " + clock
        return {"string": rule, "lang": "en", "is_recurring": True,
                "date": day + ("T" + clock + ":00" if clock else "")}
    return {"date": day + ("T" + clock + ":00" if clock else "")}


def as_task(uid, fields, old=None):
    task = {"uid": uid, **fields}
    if old and old.get("resume") and fields["repeat"] and fields["due"] == old["resume"]:
        task.update(done=True, due=old["due"], resume=old["resume"])
    elif task["done"] and task["repeat"]:
        # A permanently closed Todoist series is history, not another future occurrence.
        task["repeat"] = ""
    elif old and not task["done"] and old.get("endsAt"):
        task["endsAt"] = old["endsAt"]
    return {k: v for k, v in task.items() if v or k == "done"}


def merge(base, local, remote):
    """Merge independent edits. A competing edit to the same field needs a local copy."""
    merged = remote.copy()
    conflict = False
    for group in (("title",), ("starred",), ("done",), ("due", "repeat")):
        def values(row):
            return tuple(row[k] for k in group)
        if values(local) != values(base):
            if values(remote) not in (values(local), values(base)):
                conflict = True
            else:
                merged.update({k: local[k] for k in group})
    return merged, conflict


def review_copy(task):
    copy = {**task, "uid": str(uuid.uuid4()), "review": True, "done": False}
    copy.pop("endsAt", None)
    copy.pop("resume", None)
    return copy


def read_changes(client, state):
    """Check scope on every read, including retries of saved outgoing batches."""
    cursor = state.get("cursor") or "*"
    data = client.read(cursor)
    full = data.get("full_sync", cursor == "*")
    if not data.get("sync_token") or not isinstance(data.get("items", []), list) or (full and "items" not in data):
        raise Problem("Incomplete sync response. Local changes are safe.")
    user = data.get("user") or {}
    if user.get("id") and str(user["id"]) != state["account"]:
        raise Problem("Wrong Todoist account. Reconnect with the original account.")
    project = next((p for p in data.get("projects", []) if str(p["id"]) == state["project"]), None)
    if (full and not project) or (project and not private(project)):
        raise Problem("The linked project is missing, shared or archived. Sync stopped.")
    if project:
        state["name"] = project["name"]
    changes = {str(item["id"]): item for item in data.get("items", [])}
    return changes, data["sync_token"], full


def in_project(item, state):
    return not item.get("is_deleted") and str(item.get("project_id")) == state["project"]


def pull(client, state, tasks):
    """Build a read-only reconciliation and a durable batch, never send changes here."""
    changes, cursor, full = read_changes(client, state)
    linked = state["links"]
    incoming = {rid: t for rid, t in changes.items()
                if in_project(t, state)}
    for link in linked.values():
        incoming.pop(link["id"], None)

    local = {t["uid"]: t for t in tasks}
    if len(local) != len(tasks):
        raise Problem("Duplicate local IDs. Sync paused to protect your list.")
    pending, copies, deleted = [], [], set(state.get("deleted", []))
    cleared = set(state.get("cleared", []))
    for uid, link in list(linked.items()):
        rid, base = link["id"], link["base"]
        change = changes.get(rid)
        task = local.get(uid)
        if change and not in_project(change, state):
            # Deletion or a move out of this project ends the link.
            if task and local_fields(task) != base:
                copies.append(review_copy(task))
            local.pop(uid, None)
            del linked[uid]
            continue
        if full and not change and not base["done"]:
            # Full reads omit archived tasks. Never infer a deletion from mere absence.
            if task:
                copies.append(review_copy(task))
                del local[uid]
            del linked[uid]
            continue
        remote = remote_fields(change) if change else base
        if change:
            link["parent"] = change.get("parent_id")
        if not task:
            if uid in cleared and remote["done"]:
                del linked[uid]
            elif remote != base:
                # A newer phone edit takes precedence over a queued local removal.
                local[uid] = as_task(uid, remote)
                link["base"] = remote
            elif uid in deleted and not base["done"]:
                pending.append({"uid": uid, "target": None})
            elif uid in cleared and not base["done"]:
                # The user checked it off and cleared history before the next sync.
                pending.append({"uid": uid, "target": {**base, "done": True}})
            else:
                # Clearing completed tasks is a local history operation.
                del linked[uid]
            continue
        fields = local_fields(task)
        merged, conflict = merge(base, fields, remote)
        if conflict:
            copies.append(review_copy(task))
        link["base"] = remote
        local[uid] = as_task(uid, merged, task)
        if merged != remote:
            closing = bool(task.get("resume") and task.get("due") == remote["due"]
                           and merged["repeat"] == remote["repeat"] and merged["due"] != remote["due"])
            pending.append({"uid": uid, "target": merged, "advance": closing})

    # Match identical tasks one-to-one at first connection only. Repeated titles
    # stay separate and all later joins use IDs, never text.
    candidates = {}
    for uid, task in local.items():
        if uid in linked or task.get("review") or task["done"]:
            continue
        fields = local_fields(task)
        candidates.setdefault(tuple(sorted(fields.items())), []).append(uid)
    for rid, item in incoming.items():
        if item.get("checked"):
            continue
        fields = remote_fields(item)
        matches = candidates.get(tuple(sorted(fields.items()))) if not state.get("initialized") else None
        uid = matches.pop(0) if matches else str(uuid.uuid4())
        linked[uid] = {"id": rid, "base": fields, "parent": item.get("parent_id")}
        if uid not in local:
            local[uid] = as_task(uid, fields)
    for uid, task in local.items():
        if uid not in linked and not task["done"] and not task.get("review"):
            pending.append({"uid": uid, "target": local_fields(task)})

    state.update(cursor=cursor, initialized=True,
                 cleared=[p["uid"] for p in pending if p["uid"] in cleared],
                 deleted=[p["uid"] for p in pending if p["target"] is None])
    if pending:
        # Two commands at most per change (update and close/reopen).
        state["batch"] = {"nonce": str(uuid.uuid4()), "jobs": pending[:50]}
    return {"state": state, "tasks": list(local.values()) + copies}


def commands_for(job, state):
    uid, target = job["uid"], job["target"]
    link = state["links"].get(uid)
    nonce = uuid.UUID(state["batch"]["nonce"])

    def command(kind, args):
        return {"type": kind, "args": args, "uuid": str(uuid.uuid5(nonce, uid + "/" + kind))}

    if target is None:
        if not link or uid not in state["deleted"]:
            raise Problem("Unconfirmed removal. Sync paused.")
        return [command("item_delete", {"id": link["id"]})]
    before = link["base"] if link else {}
    args = {}
    if before.get("title") != target["title"]:
        args["content"] = target["title"]
    if before.get("starred") != target["starred"]:
        args["priority"] = 4 if target["starred"] else 1
    if not job.get("advance") and any(before.get(k, "") != target[k] for k in ("repeat", "due")):
        args["due"] = due_payload(target)
    if not link:
        args.update(project_id=state["project"], auto_parse_labels=False)
        cmd = command("item_add", args)
        cmd["temp_id"] = str(uuid.uuid5(nonce, uid + "/temp"))
        return [cmd]
    rid = link["id"]
    commands = []
    if before["done"] and not target["done"]:
        commands.append(command("item_uncomplete", {"id": rid}))
    if args:
        commands.append(command("item_update", {"id": rid, **args}))
    if job.get("advance") or (target["done"] and not before["done"]):
        commands.append(command("item_close", {"id": rid}))
    return commands


def push(client, state):
    """Replay exactly the saved batch on timeouts. Acknowledge successes individually."""
    # A saved batch may be days old. Leave the cursor untouched so the next
    # pull can merge concurrent changes or detach tasks moved out of the project.
    changes, _, full = read_changes(client, state)
    parents = {link.get("parent") for link in state["links"].values() if not link["base"]["done"]}
    parents.update(t.get("parent_id") for t in changes.values() if in_project(t, state))
    groups = []
    for job in state["batch"]["jobs"]:
        link = state["links"].get(job["uid"])
        if link:
            change = changes.get(link["id"])
            if change and (not in_project(change, state) or remote_fields(change) != link["base"]):
                continue
            if full and not change and not link["base"]["done"]:
                continue
            closing = job["target"] is None or job.get("advance") or job["target"]["done"]
            if closing and link["id"] in parents:
                return {"state": {k: v for k, v in state.items() if k != "batch"},
                        "error": "Move the subtasks out of their parent in Todoist, then sync again."}
        groups.append((job, commands_for(job, state)))
    commands = [command for _, group in groups for command in group]
    response = client.write(commands) if commands else {}
    statuses, mapping = response.get("sync_status", {}), response.get("temp_id_mapping", {})
    failed = False
    for job, commands in groups:
        uid, target = job["uid"], job["target"]
        if any(cmd["uuid"] not in statuses for cmd in commands):
            raise Problem("Incomplete acknowledgement. Retrying safely.", retry=True)
        if any(statuses[cmd["uuid"]] != "ok" for cmd in commands):
            failed = True
            continue
        if target is None:
            del state["links"][uid]
            state["deleted"].remove(uid)
        elif uid in state["links"]:
            state["links"][uid]["base"] = target
        else:
            rid = mapping.get(commands[0]["temp_id"])
            if not rid:
                raise Problem("Waiting for a Todoist task ID.", retry=True)
            state["links"][uid] = {"id": str(rid), "base": target}
    del state["batch"]
    # Keep the pre-write read cursor. The next pull must include concurrent
    # phone edits and Todoist's canonical dates for recurring tasks.
    result = {"state": state}
    if failed:
        result["error"] = "Some changes were rejected. Check your Todoist project and retry."
    return result


def run(request, profile, client_factory=Client, vault=secret):
    op = request["op"]
    state = request.get("state") or {}
    account = state.get("account", "")
    if op == "disconnect":
        if state.get("remember"):
            try:
                vault("clear", profile, account)
            except Problem:
                return {"warning": "Disconnected. Remove the saved Desktop Todo token from your keyring manually."}
        return {}
    token = request.get("token", "").strip()
    if not token and state.get("remember"):
        token = vault("lookup", profile, account)
    if not token:
        raise Problem("Reconnect to Todoist to resume syncing.")
    client = client_factory(token)
    if op in ("preview", "connect"):
        info = inspect(client.read(), state)
        if op == "preview":
            return {"preview": info}
        if info != request["preview"]:
            raise Problem("The project changed. Preview again to connect.")
        remember = bool(request.get("remember"))
        pid = info["project"] or create_project(client, info["account"])
        if remember:
            vault("store", profile, info["account"], token)
        elif state.get("remember"):
            vault("clear", profile, account)
        if not state:
            state = {"account": info["account"], "project": pid, "links": {}, "deleted": []}
        state.update(name=info["name"], remember=remember)
        return {"state": state}
    if not account or not state.get("project") or not isinstance(state.get("links"), dict):
        raise Problem("Missing sync settings. Reconnect to Todoist.")
    if op == "pull" and not state.get("batch"):
        return pull(client, state, request["tasks"])
    if op == "push" and state.get("batch"):
        return push(client, state)
    raise Problem("Check your sync settings.")


def handle_json(line, profile):
    try:
        result = run(json.loads(line), profile)
    except Problem as exc:
        result = {"error": str(exc), "retry": exc.retry, "delay": exc.delay}
    except (OSError, http.client.HTTPException):
        result = {"error": "Offline. Changes are saved locally.", "retry": True}
    except Exception:
        # Do not expose input, network bodies, keyring output or tracebacks in shell logs.
        result = {"error": "Unexpected sync data. Check your connection and retry."}
    return json.dumps(result, ensure_ascii=True, separators=(",", ":"))


if __name__ == "__main__":
    print(handle_json(sys.stdin.buffer.readline(), "widget"), flush=True)
