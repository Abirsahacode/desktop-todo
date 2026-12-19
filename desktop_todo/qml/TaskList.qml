import QtQml

QtObject {
    id: tasks

    // Keep the original order even while the view is sorted or filtered.
    // Keys are local to this session. Duplicate titles are independent tasks.
    property var items: []
    property int nextKey: 1
    property bool hideCompleted: false
    readonly property int count: items.length
    readonly property int completed: items.filter(t => t.done).length
    readonly property var rows: {
        const priority = []
        const others = []
        for (const task of items) {
            if (task.done && hideCompleted) continue
            if (task.starred && !task.done) priority.push(task)
            else others.push(task)
        }
        return priority.concat(others)
    }

    signal edited()

    function add(titles) {
        if (!titles.length) return
        const additions = titles.map(title => ({
            key: nextKey++, title, done: false, starred: false
        }))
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

    function removeMatching(predicate) {
        const removed = items.filter(predicate)
        if (removed.length) {
            items = items.filter(t => !predicate(t))
            edited()
        }
        return removed
    }

    function undo(removed) {
        if (!removed.length) return
        items = items.concat(removed).sort((a, b) => a.key - b.key)
        edited()
    }

    function snapshot() {
        return items.map(t => t.starred
                         ? { title: t.title, done: t.done, starred: true }
                         : { title: t.title, done: t.done })
    }

    function restore(saved) {
        if (!Array.isArray(saved) || !saved.every(t =>
                t && typeof t.title === "string" && typeof t.done === "boolean"
                && (t.starred === undefined || typeof t.starred === "boolean")))
            throw new Error("Invalid task list")
        items = saved.map(t => ({
            key: nextKey++, title: t.title, done: t.done, starred: t.starred === true
        }))
    }
}
