import copy
import json
import socket
import unittest
from unittest.mock import patch

from desktop_todo.qml import todoist_sync as sync


def remote(id="phone", title="On my phone", **changes):
    return {"id": id, "project_id": "personal", "content": title, "checked": False,
            "priority": 1, "due": None, **changes}


def local(uid="local-test-001", title="On my desktop", **changes):
    return {"uid": uid, "title": title, "done": False, **changes}


def initial():
    return dict(project="personal", account="user", links={}, deleted=[])


class FakeTodoist:
    """In-memory API with server-side command deduplication and change cursors."""
    def __init__(self):
        self.projects = [{"id": "personal", "name": sync.PROJECT, "shared": False}]
        self.items = {}
        self.version = 0
        self.executed = {}
        self.batches = []

    def put(self, *rows):
        for row in rows:
            self.version += 1
            self.items[row["id"]] = {**row, "version": self.version}

    def read(self, cursor="*"):
        changed = [row for row in self.items.values() if cursor == "*" or row["version"] > int(cursor)]
        return copy.deepcopy(dict(user={"id": "user", "full_name": "Example"}, projects=self.projects,
                                  full_sync=cursor == "*", sync_token=str(self.version), items=changed))

    def write(self, commands):
        self.batches.append(commands)
        result = {"sync_status": {}, "temp_id_mapping": {}}
        for cmd in commands:
            kind, args, key = cmd["type"], cmd["args"], cmd["uuid"]
            result["sync_status"][key] = "ok"
            if key not in self.executed:
                rid = args.get("id") or f"created-{len(self.executed)}"
                if kind == "project_add":
                    self.projects.append({"name": args["name"], "id": rid})
                else:
                    old = self.items.get(rid) or remote(id=rid)
                    row = {**old, **args}
                    if kind == "item_close":
                        if (row.get("due") or {}).get("is_recurring"):
                            row["due"] = {**row["due"], "date": "2029-04-11"}
                        else:
                            row["checked"] = True
                    if kind == "item_uncomplete":
                        row["checked"] = False
                    if kind == "item_delete":
                        row["is_deleted"] = True
                    self.put(row)
                self.executed[key] = rid
            if "temp_id" in cmd:
                result["temp_id_mapping"][cmd["temp_id"]] = self.executed[key]
        return result


class TestSync(unittest.TestCase):
    def setUp(self):
        self.api = FakeTodoist()
        self.state = initial()

    def read(self, tasks):
        reply = sync.pull(self.api, self.state, tasks)
        self.state = reply["state"]
        return reply["tasks"]

    def write(self):
        result = sync.push(self.api, self.state)
        self.assertNotIn("error", result)
        self.state = result["state"]

    def test_preview_only_then_create_private_project(self):
        self.api.projects.clear()
        request = {"op": "preview", "token": "dummy"}
        preview = sync.run(request, "widget", lambda token: self.api)["preview"]
        self.assertFalse(self.api.batches)
        self.assertFalse(preview["project"])
        request.update(op="connect", preview=preview)
        response = sync.run(request, "widget", lambda token: self.api)
        self.assertEqual(response["state"]["project"], "created-0")
        self.assertNotIn("dummy", json.dumps(response))

    def test_refuses_shared_account_switch_and_changed_preview(self):
        self.api.projects[0]["shared"] = True
        with self.assertRaises(sync.Problem):
            sync.inspect(self.api.read(), {})
        with self.assertRaises(sync.Problem):
            self.read([local()])
        self.api.projects[0]["shared"] = False
        with self.assertRaises(sync.Problem):
            sync.inspect(self.api.read(), {**initial(), "account": "wrong"})
        preview = sync.inspect(self.api.read(), {})
        self.api.put(remote())
        with self.assertRaises(sync.Problem):
            sync.run(dict(op="connect", token="x", preview=preview), "widget", lambda token: self.api)
        self.assertFalse(self.api.batches)

    def test_first_merge_duplicate_titles_scope_and_no_layout_upload(self):
        self.api.put(remote("a", "Same"), remote("b", "Same"), remote(project_id="inbox"))
        tasks = self.read([local("local-one", "Same"), local("local-two", "Same"),
                           local(endsAt=9000, due="2029-04-10 09:00", starred=True),
                           local("local-old", done=True)])
        self.assertEqual(len(tasks), 4)
        self.write()
        self.assertEqual(len(self.api.executed), 1)
        command = self.api.batches[0][0]
        self.assertEqual(command["type"], "item_add")
        self.assertEqual(command["args"]["project_id"], "personal")
        self.assertEqual(command["args"]["priority"], 4)
        self.assertEqual(command["args"]["due"]["date"], "2029-04-10T09:00:00")
        self.assertNotIn("endsAt", str(command))
        self.assertEqual(self.read(tasks)[2]["endsAt"], 9000)
        self.assertNotIn("batch", self.state)

    def test_replay_after_lost_response_and_restart(self):
        self.read([local()])
        saved = json.dumps(self.state)
        self.write()
        self.state = json.loads(saved)
        self.write()
        self.assertEqual(self.api.batches[0], self.api.batches[1])
        self.assertEqual(len(self.api.items), 1)
        self.assertIn("local-test-001", self.state["links"])

    def test_phone_edits_merge_and_competing_titles_survive(self):
        self.api.put(remote())
        task, = self.read([])
        self.api.put(remote(priority=4))
        task, = self.read([{**task, "title": "New name"}])
        self.assertTrue(task["starred"])
        self.write()
        self.assertEqual(self.api.items["phone"]["content"], "New name")
        self.api.put(remote(title="Phone name", priority=4))
        merged, copy_task = self.read([{**task, "title": "Desktop name"}])
        self.assertEqual(merged["title"], "Phone name")
        self.assertEqual(copy_task["title"], "Desktop name")
        self.assertTrue(copy_task["review"])
        self.assertNotIn("batch", self.state)
        self.read([merged, copy_task])
        self.assertNotIn("batch", self.state)

    def test_explicit_removal_only_and_no_edits_to_moved_items(self):
        self.api.put(remote("first"), remote("second"), remote("third"), remote("fourth"))
        a, b, c, d = self.read([])
        self.state["deleted"] = [a["uid"], b["uid"], c["uid"]]
        self.api.put(remote("second", project_id="other"), remote("third", "Changed"))
        restored, = self.read([])
        self.assertEqual(restored["title"], "Changed")
        self.write()
        self.assertEqual(len(self.api.executed), 1)
        self.assertEqual(self.api.batches[0][0]["args"], {"id": "first"})
        self.assertTrue(self.api.items["first"]["is_deleted"])

    def test_phone_delete_keeps_only_changed_local_copy(self):
        self.api.put(remote(), remote("second"))
        one, two = self.read([])
        self.api.put(remote(is_deleted=True), remote("second", is_deleted=True))
        kept, = self.read([one, {**two, "title": "Edited offline"}])
        self.assertTrue(kept["review"])
        self.assertFalse(self.state["links"])
        self.assertNotIn("batch", self.state)

    def test_complete_reopen_and_history_cleanup(self):
        self.api.put(remote())
        task, = self.read([])
        task, = self.read([{**task, "done": True}])
        self.write()
        self.assertTrue(self.api.items["phone"]["checked"])
        task, = self.read([{**task, "done": False}])
        self.write()
        self.assertFalse(self.api.items["phone"]["checked"])
        self.api.put(remote(checked=True))
        done, = self.read([task])
        self.assertTrue(done["done"])
        self.read([])
        self.assertNotIn("batch", self.state)

    def test_routine_advances_once(self):
        task, = self.read([local(due="2029-04-10", repeat="daily")])
        self.write()
        task, = self.read([{**task, "done": True, "resume": "2029-04-11"}])
        self.write()
        self.assertEqual([c["type"] for c in self.api.batches[-1]], ["item_close"])
        task, = self.read([task])
        self.assertEqual(task["resume"], "2029-04-11")
        self.assertNotIn("batch", self.state)
        task.pop("resume")
        task.update(done=False, due="2029-04-11")
        self.read([task])
        self.assertNotIn("batch", self.state)

    def test_batch_limit_and_partial_failure(self):
        tasks = self.read([local(f"local-uid-{i}") for i in range(115)])
        self.assertEqual(len(self.state["batch"]["jobs"]), 50)
        self.write()
        self.read(tasks)
        self.write()
        self.read(tasks)
        self.write()
        self.read(tasks)
        self.assertEqual(len(self.api.executed), 115)
        self.assertNotIn("batch", self.state)
        self.read([{**t, "starred": True} for t in tasks])
        def fail_one(commands):
            return {"sync_status": {c["uuid"]: "ok" if i else {"error_code": 1}
                                    for i, c in enumerate(commands)}}
        self.api.write = fail_one
        result = sync.push(self.api, self.state)
        self.assertIn("error", result)
        links = list(result["state"]["links"].values())
        self.assertFalse(links[0]["base"]["starred"])
        self.assertTrue(links[1]["base"]["starred"])

    def test_timeout_and_rate_limit_do_not_expose_secrets(self):
        with patch.object(sync.http.client, "HTTPSConnection") as connection:
            request = json.dumps({"op": "preview", "token": "dummy-token"})
            connection.return_value.request.side_effect = socket.timeout("dummy-token")
            response = sync.handle_json(request, "window")
            self.assertTrue(json.loads(response)["retry"])
            self.assertNotIn("dummy-token", response)
            connection.return_value.request.side_effect = None
            http_reply = connection.return_value.getresponse.return_value
            http_reply.status = 429
            http_reply.getheader.return_value = "120"
            self.assertEqual(json.loads(sync.handle_json(request, "window"))["delay"], 120)


    def test_clear_done_while_offline_completes_instead_of_deleting(self):
        self.api.put(remote())
        task, = self.read([])
        self.state["cleared"] = [task["uid"]]
        self.read([])
        self.write()
        self.assertEqual([c["type"] for c in self.api.batches[0]], ["item_close"])
        self.assertEqual(self.read([]), [])
        self.assertFalse(self.state["links"])
        self.assertFalse(self.state["cleared"])

    def test_recheck_project_and_tasks_before_replaying_an_offline_batch(self):
        self.api.put(remote())
        task, = self.read([])
        self.state["deleted"] = [task["uid"]]
        self.read([])
        self.api.projects[0]["shared"] = True
        with self.assertRaises(sync.Problem):
            self.write()
        self.api.projects[0]["shared"] = False
        self.api.put(remote(project_id="elsewhere"))
        self.write()
        self.assertFalse(self.api.batches)
        self.assertEqual(self.read([]), [])
        self.assertFalse(self.state["links"])

    def test_prevent_cascading_removal(self):
        self.api.put(remote(), remote("child", parent_id="phone"))
        parent, child = self.read([])
        self.state["deleted"] = [parent["uid"]]
        self.read([child])
        self.assertIn("subtasks", sync.push(self.api, self.state)["error"])
        self.assertFalse(self.api.batches)

    def test_disconnect_without_keyring_still_removes_local_access(self):
        def unavailable(*args):
            raise sync.Problem("Locked")
        result = sync.run(dict(op="disconnect", state={**initial(), "remember": True}),
                          "widget", vault=unavailable)
        self.assertIn("warning", result)
