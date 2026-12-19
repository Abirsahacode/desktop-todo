import QtQuick

ListModel {
    id: tasks

    signal edited()
    readonly property int completed: {
        let count = 0
        for (let i = 0; i < tasks.count; ++i)
            if (tasks.get(i).done) ++count
        return count
    }

    function add(text) {
        const title = text.trim()
        if (!title) return false
        append({title: title, done: false})
        edited()
        return true
    }

    function toggle(index) {
        setProperty(index, "done", !get(index).done)
        edited()
    }

    function take(index) {
        const item = {title: get(index).title, done: get(index).done}
        remove(index)
        edited()
        return item
    }

    function undo(index, item) {
        insert(Math.min(index, count), item)
        edited()
    }

    function snapshot() {
        const items = []
        for (let i = 0; i < count; ++i)
            items.push({title: get(i).title, done: get(i).done})
        return items
    }

    function restore(items) {
        if (!Array.isArray(items) || !items.every(item =>
                item && typeof item.title === "string" && typeof item.done === "boolean"))
            throw new Error("Invalid task list")
        clear()
        for (const item of items)
            append({title: item.title, done: item.done})
    }
}
