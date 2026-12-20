pragma ComponentBehavior: Bound
import QtQuick

QtObject {
    id: sync
    required property var host
    property var state: null
    property bool page: false
    property bool connected: false
    property bool paused: false
    property bool dirty: false
    property bool blocked: false
    property int seconds: 60
    property double lastSync: 0
    property string error: ""
    property string operation: ""
    property var preview: null
    property int revision: 0
    property int startedRevision: 0
    property int failures: 0
    property double nextAllowed: 0
    property string sessionToken: ""
    property string connectingToken: ""
    property var sentDeletes: []
    readonly property bool busy: operation !== ""
    readonly property string status: busy ? (operation === "preview" ? "Checking account…" : "Syncing…")
        : !connected ? (state ? "Disconnected" : "Off")
        : paused ? "Paused" : dirty || state?.batch ? "Changes pending"
        : lastSync ? "Synced " + Qt.formatDateTime(new Date(lastSync), "MMM d, HH:mm") : "Ready"
    signal request(string payload)
    signal clearInput()

    property Timer wake: Timer {
        onTriggered: sync.run()
    }

    function snapshot() {
        // Whitelist saved fields. The API token is never serialized.
        return {state, connected, paused, seconds, lastSync, dirty}
    }

    function restore(saved) {
        if (!saved?.state?.account || !saved.state.project || !saved.state.links
                || !Array.isArray(saved.state.deleted))
            throw new Error("Missing sync metadata")
        state = saved.state
        connected = saved.connected === true && state.remember === true
        paused = saved.paused === true
        seconds = [30, 60, 300].includes(saved.seconds) ? saved.seconds : 60
        lastSync = Number(saved.lastSync) || 0
        dirty = !!saved.dirty
    }

    function changed() {
        revision++
        if (!state) return
        dirty = true
        if (!busy && !failures) schedule(1800)
    }

    function remove(task) {
        if (!state || !task.uid) return
        if (!state.cleared) state.cleared = []
        const queue = task.done && !task.repeat ? state.cleared : state.deleted
        if (!queue.includes(task.uid)) queue.push(task.uid)
    }

    function restoreRemoved(uid) {
        if (!state) return
        state.deleted = state.deleted.filter(id => id !== uid)
        state.cleared = (state.cleared || []).filter(id => id !== uid)
    }

    function schedule(ms) {
        wake.stop()
        if (!connected || paused || blocked || busy || !host.ready) return
        wake.interval = Math.min(2147483000, Math.max(ms, nextAllowed - Date.now()))
        wake.start()
    }

    function setPaused(value) {
        paused = value
        if (!value) blocked = false
        host.edited()
        schedule(100)
    }

    function send(op, data) {
        if (busy || !host.ready) return
        wake.stop()
        operation = op
        error = ""
        startedRevision = revision
        sentDeletes = state ? state.deleted.slice() : []
        request(JSON.stringify(Object.assign({op, state}, data)))
    }

    function check(token) {
        preview = null
        send("preview", {token: token.trim()})
    }

    function connectAccount(token, remember) {
        if (!preview || busy || host.saveFailed) return
        connectingToken = token.trim()
        send("connect", {token: connectingToken, preview, remember})
    }

    function disconnectAccount() {
        if (busy) return
        paused = true
        host.edited()
        send("disconnect", {})
    }

    function run(manual = false) {
        if (!connected || paused || busy || !host.ready) return
        if (manual) blocked = false
        if (host.editingList || host.saveFailed || Date.now() < nextAllowed) {
            schedule(1200)
            return
        }
        if (state.batch) send("push", {token: sessionToken})
        else send("pull", {token: sessionToken, tasks: host.tasks.snapshot()})
    }

    function fail(message, retry, delay) {
        error = message
        blocked = !retry
        failures++
        nextAllowed = Date.now() + (delay || 0) * 1000
        if (retry) schedule(Math.min(900000, 15000 * Math.pow(2, failures - 1)))
    }

    function receive(raw) {
        const op = operation
        if (!op) return
        operation = ""
        try {
            const reply = JSON.parse(raw)
            if (op === "push" && reply.state) {
                // Preserve removals made while the worker was waiting for Todoist.
                const pending = state.deleted.filter(id => !sentDeletes.includes(id))
                reply.state.deleted = reply.state.deleted.filter(id => state.deleted.includes(id)).concat(pending)
                reply.state.cleared = state.cleared || []
                state = reply.state
                host.edited()
            }
            if (reply.error) {
                if (op === "connect") preview = null
                fail(reply.error, reply.retry, reply.delay)
                return
            }
            failures = 0
            blocked = false
            nextAllowed = 0
            if (op === "preview") {
                preview = reply.preview
                return
            }
            if (op === "disconnect") {
                sessionToken = ""
                connected = false
                paused = false
                state.remember = false
                error = reply.warning || ""
                preview = null
                clearInput()
                host.edited()
                return
            }
            if (op === "connect") {
                if (state) {
                    reply.state.deleted = state.deleted
                    reply.state.cleared = state.cleared || []
                }
                sessionToken = reply.state.remember ? "" : connectingToken
                state = reply.state
                connected = true
                paused = false
                dirty = true
                preview = null
                host.tasks.enableIds()
                clearInput()
                host.edited()
                schedule(100)
                return
            }
            if (op === "pull") {
                // Ignore an outdated read. The next request reuses the original cursor.
                if (revision !== startedRevision || host.editingList || host.saveFailed) {
                    schedule(1200)
                    return
                }
                if (!reply.state || !Array.isArray(reply.tasks)) throw new Error("Incomplete reply")
                const changed = JSON.stringify(reply.tasks) !== JSON.stringify(host.tasks.snapshot())
                if (changed) host.tasks.restore(reply.tasks, true)
                state = reply.state
                dirty = !!state.batch
                if (!dirty) lastSync = Date.now()
                host.edited()
                schedule(dirty ? 100 : seconds * 1000)
            } else {
                // Read back server-side changes, including advanced recurring dates.
                schedule(400)
            }
        } catch (e) {
            fail("Couldn’t run the sync helper. Check Python 3 and retry.", false, 0)
        } finally {
            connectingToken = ""
        }
    }
}
