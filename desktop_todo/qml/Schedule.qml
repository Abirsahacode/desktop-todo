import QtQml

// Calendar dates stay in local time. A date without a time is due at day's end.
QtObject {
    property double now: Date.now()
    readonly property string today: dateKey(new Date(now))

    function dateKey(date) {
        return Qt.formatDate(date, "yyyy-MM-dd")
    }

    function localDate(key) {
        return new Date(+key.slice(0, 4), +key.slice(5, 7) - 1, +key.slice(8, 10), 12)
    }

    function valid(key) {
        return typeof key === "string"
                && /^[1-9]\d{3}-\d\d-\d\d( ([01]\d|2[0-3]):[0-5]\d)?$/.test(key)
                && dateKey(localDate(key)) === key.slice(0, 10)
    }

    function shift(key, days) {
        const date = localDate(key)
        date.setDate(date.getDate() + days)
        return dateKey(date) + key.slice(10)
    }

    function nextDue(due, cadence) {
        if (cadence === "daily")
            return shift(due.slice(0, 10) < today ? today + due.slice(10) : due, 1)
        if (due.slice(0, 10) >= today) return shift(due, 7)
        const days = (localDate(due).getDay() - localDate(today).getDay() + 7) % 7
        return shift(today, days || 7) + due.slice(10)
    }

    function overdue(due) {
        if (!due) return false
        return due.length === 10 ? due < today
             : due < today + " " + Qt.formatTime(new Date(now), "HH:mm")
    }

    function label(due, cadence) {
        if (!due) return ""
        const key = due.slice(0, 10)
        const day = key === today ? "Today" : key === shift(today, 1) ? "Tomorrow"
                  : Qt.formatDate(localDate(key), key.slice(0, 4) === today.slice(0, 4)
                                  ? "MMM d" : "MMM d, yyyy")
        return day + due.slice(10) + (cadence ? "  ·  " + cadence : "")
    }

    // Parse only trailing date expressions. A leading backslash quotes a literal title.
    function parse(line) {
        let title = line.trim()
        if (title.startsWith("\\") && title.slice(1).trim())
            return {title: title.slice(1).trim()}
        const literal = {title}
        const frequency = /\s+(daily|weekly|every day|every week)$/i
        const repeatMatch = title.match(frequency)
        let repeat = repeatMatch ? (/daily|day/i.test(repeatMatch[1]) ? "daily" : "weekly") : ""
        if (repeatMatch) title = title.slice(0, repeatMatch.index).trim()
        const time = title.match(/\s+(?:at\s+)?(\d{1,2})(?::(\d\d))?\s*(am|pm)?$/i)
        let clock = ""
        if (time && (time[2] || time[3])) {
            let h = +time[1], m = +(time[2] || 0)
            if (m > 59 || (time[3] ? h < 1 || h > 12 : h > 23)) return literal
            if (time[3]) h = h % 12 + (time[3].toLowerCase() === "pm" ? 12 : 0)
            clock = " " + ("0" + h).slice(-2) + ":" + ("0" + m).slice(-2)
            title = title.slice(0, time.index).trim()
            const beforeTime = title.match(frequency)
            if (!repeat && beforeTime) {
                repeat = /daily|day/i.test(beforeTime[1]) ? "daily" : "weekly"
                title = title.slice(0, beforeTime.index).trim()
            }
        }
        const day = title.match(/\s+(today|tomorrow|\d{4}-\d\d-\d\d|(?:(?:next|every) )?(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday))$/i)
        if (!day && !repeat && !clock) return literal
        let due = today, cadence = repeat
        if (day) {
            title = title.slice(0, day.index).trim()
            const token = day[1].toLowerCase()
            if (token === "tomorrow") due = shift(today, 1)
            else if (/^\d/.test(token)) due = token
            else if (token !== "today") {
                const days = ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"]
                const offset = (days.indexOf(token.split(" ").pop()) + 7 - localDate(today).getDay()) % 7
                due = shift(today, offset || (token.startsWith("next ") ? 7 : 0))
                if (token.startsWith("every ")) cadence = "weekly"
            }
        }
        if (!title || !valid(due + clock)) return literal
        return {title, due: due + clock, repeat: cadence}
    }
}
