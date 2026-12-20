import QtQml

QtObject {
    id: tasks
    property Schedule schedule: Schedule {}
    property var items: []
    property int nextKey: 1
    property bool linked: false
    readonly property int reviews: items.filter(t => t.review).length

    function newId() {
        // This identifier is for joining rows across sessions, never for authentication.
        return "local-" + Date.now().toString(36) + "-" + nextKey + "-" + Math.random().toString(36).slice(2)
    }

    function enableIds() {
        linked = true
        items = items.map(t => t.uid ? t : Object.assign({}, t, {uid: newId()}))
    }
    property bool hideCompleted: true
    readonly property int count: items.length
    readonly property int completed: items.filter(t => t.done).length
    readonly property int clearable: items.filter(t => t.done && !t.repeat).length
    readonly property int openCount: count - completed
    readonly property var focusTask: items.find(t => t.endsAt) ?? null
    readonly property var rows: {
        const priority = [], others = [], done = []
        for (const task of items) {
            if (task.done) {
                if (!hideCompleted) done.push(task)
            } else if (task.starred) priority.push(task)
            else others.push(task)
        }
        return priority.concat(others, done)
    }
    readonly property var nextTask: openCount ? rows[0] : null
    signal edited()

    function add(titles) {
        if (!titles.length) return
        const additions = titles.map(line => Object.assign(
            {key: nextKey++, done: false, starred: false}, schedule.parse(line)))
        if (linked) for (const task of additions) task.uid = newId()
        items = items.concat(additions)
        edited()
    }

    function update(key, changes) {
        const i = items.findIndex(t => t.key === key)
        if (i < 0) return
        const revised = items.slice()
        revised[i] = Object.assign({}, items[i], changes)
        items = revised
        edited()
    }

    function rename(key, text) {
        const title = text.trim()
        if (!title) return false
        update(key, {title})
        return true
    }

    function toggle(task) {
        const resume = !task.done && task.repeat ? schedule.nextDue(task.due, task.repeat) : ""
        update(task.key, {done: !task.done, resume, endsAt: 0})
    }

    function setSchedule(task, due, cadence) {
        const resume = task.done && cadence ? schedule.nextDue(due, cadence) : ""
        update(task.key, {due, repeat: cadence, resume})
    }

    function refresh(time) {
        schedule.now = time
        if (!items.some(t => t.resume && t.resume.slice(0, 10) <= schedule.today)) return
        items = items.map(t => t.resume && t.resume.slice(0, 10) <= schedule.today
                          ? Object.assign({}, t, {done: false, due: t.resume, resume: ""}) : t)
        edited()
    }

    function focus(key, minutes) {
        const end = Date.now() + minutes * 60000
        items = items.map(t => Object.assign({}, t, {endsAt: t.key === key && !t.done ? end : 0}))
        edited()
    }

    // Only permute slots in the same group so starring and un-starring remain reversible.
    function move(from, to) {
        const task = rows[from], target = rows[to]
        if (!task || !target || from === to || task.done || target.done
                || !!task.starred !== !!target.starred) return
        const copy = rows.slice()
        copy.splice(to, 0, copy.splice(from, 1)[0])
        let i = task.starred ? 0 : rows.filter(t => t.starred && !t.done).length
        items = items.map(t => !t.done && !!t.starred === !!task.starred ? copy[i++] : t)
        edited()
    }

    function removeMatching(predicate) {
        const removed = []
        items.forEach((task, index) => {
            if (predicate(task)) removed.push({task, index})
        })
        if (removed.length) {
            items = items.filter(t => !predicate(t))
            edited()
        }
        return removed
    }

    function undo(removed) {
        const restored = items.slice()
        for (const entry of removed) {
            const task = Object.assign({}, entry.task)
            if (focusTask) task.endsAt = 0
            if (linked && !task.uid) task.uid = newId()
            restored.splice(entry.index, 0, task)
        }
        items = restored
        edited()
    }

    function snapshot() {
        return items.map(t => {
            const entry = {title: t.title, done: t.done}
            for (const field of ["starred", "due", "repeat", "resume", "endsAt", "uid", "review"])
                if (t[field]) entry[field] = t[field]
            return entry
        })
    }

    function restore(saved, keepKeys = false) {
        if (!Array.isArray(saved) || !saved.every(t =>
                t && typeof t.title === "string" && typeof t.done === "boolean"
                && (!linked || (typeof t.uid === "string" && /^[a-z0-9-]{8,100}$/.test(t.uid)))
                && (t.review === undefined || typeof t.review === "boolean")
                && (t.starred === undefined || typeof t.starred === "boolean")
                && (t.due === undefined || schedule.valid(t.due))
                && (t.repeat === undefined || (t.due && ["daily","weekly"].includes(t.repeat)))
                && (t.resume === undefined || (t.done && t.repeat && schedule.valid(t.resume)))
                && (!t.done || !t.repeat || t.resume)
                && (t.endsAt === undefined || (!t.done && Number.isFinite(t.endsAt) && t.endsAt > 0)))
                || saved.filter(t => t.endsAt).length > 1)
            throw new Error("Invalid task list")
        if (linked && new Set(saved.map(t => t.uid)).size !== saved.length)
            throw new Error("Duplicate task identities")
        const keys = new Map()
        if (keepKeys) for (const task of items) keys.set(task.uid, task.key)
        items = saved.map(t => Object.assign({}, t, {key: keys.get(t.uid) ?? nextKey++, starred: t.starred === true}))
    }
}
