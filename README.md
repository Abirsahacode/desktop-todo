# Desktop Todo

An offline checklist for your desktop. Star and reorder tasks, schedule routines and run a focus timer. Collapse the list to work through one task at a time. The Wayland widget can also capture tasks over other apps.

[**Download the latest release**](https://github.com/Abirsahacode/desktop-todo/releases/latest) · [Install the Wayland widget](#wayland-widget) · [Report an issue](https://github.com/Abirsahacode/desktop-todo/issues)

<img src="docs/preview.png" width="472" alt="Desktop Todo with three open tasks, two completed tasks and a daily routine">

## Choose a version

| Version | Where it lives | Requirements |
| --- | --- | --- |
| **Window** | A compact window with a pin button to keep it on top | Windows, macOS, or Linux with a compatible build |
| **Wayland widget** | Behind your apps, above the wallpaper | Linux, Quickshell and a Wayland compositor with layer shell and on-demand keyboard focus |

Both versions use the same controls. They keep separate local lists so you can run both without one overwriting the other.

## Window

Open the [release downloads](https://github.com/Abirsahacode/desktop-todo/releases/latest) and choose the archive matching your OS and processor, if available. **Extract the whole archive** before opening the app. Keep the supporting files together.

| Platform | Open after extraction |
| --- | --- |
| Windows | `DesktopTodo.exe` |
| Linux | `./DesktopTodo` inside the extracted folder |

The Linux and Windows downloads are for x86-64. Linux needs a modern glibc-based desktop with graphics and windowing libraries. The Windows version was tested under Wine. For macOS, use the Python launcher below. A native macOS build has not been verified.

These are unsigned community builds. If your OS blocks one or your architecture is missing, use the Python option below. The pin button requests an always-on-top window. Some window managers ignore this request.

### Run with Python

Download and extract the [project ZIP](https://github.com/Abirsahacode/desktop-todo/archive/refs/heads/main.zip). With Python 3.10–3.14, pip and venv installed, open **Start.cmd** on Windows or run **`sh Start.command`** on macOS or Linux. The first launch downloads Qt into a private environment inside the extracted folder. Later launches work offline. If you move the extracted folder, remove its `.desktop-todo-env` directory before launching again.

For a manual installation, use the commands below from the extracted folder instead.

**Linux or macOS**

```sh
python3 -m venv .venv
.venv/bin/python -m pip install .
.venv/bin/python -m desktop_todo
```

**Windows PowerShell**

```powershell
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install .
.\.venv\Scripts\python.exe -m desktop_todo
```

## Wayland widget

Tested with Quickshell 0.3.2 on Niri. The widget uses Qt Quick Controls, Layouts and Shapes. No Noctalia installation or special font is needed. Use the window version if your desktop lacks layer shell or doesn't allow keyboard input on the bottom layer.

From the extracted project folder, run the following commands as your normal user.

```sh
sh install.sh
qs -n -c desktop-todo
```

The installer copies the widget files into `$XDG_CONFIG_HOME/quickshell/desktop-todo` (default `~/.config/quickshell/desktop-todo`). It leaves your compositor settings alone. To try the widget without installing it, run `qs -n -p ./desktop_todo/qml`. Run only one copy of the widget at a time.

- **Move** the widget by dragging its header or the grip beside the remaining count in compact mode. The initial location is near the top right of the first screen.
- **Choose a monitor** by setting `DESKTOP_TODO_OUTPUT` to its connector name. For example, run `DESKTOP_TODO_OUTPUT=DP-1 qs -n -c desktop-todo`.
- **Stop** an installed widget with `qs kill -c desktop-todo`.
- **Update** by stopping the widget, rerunning `sh install.sh` from the new download, and starting it again.
- **Uninstall** by removing its startup entry, stopping the widget and running `sh install.sh uninstall`. The installer leaves saved tasks and unrelated files alone.

For optional automatic startup, add the appropriate line to your compositor configuration.

| Compositor | Startup entry |
| --- | --- |
| Niri | `spawn-at-startup "qs" "-n" "-c" "desktop-todo"` |
| Sway | `exec qs -n -c desktop-todo` |
| Hyprland | `exec-once = qs -n -c desktop-todo` |

### Quick capture on Wayland

While the widget is running, call `qs ipc -c desktop-todo call todo capture` to toggle a small entry field above other apps. This example adds **Super+T** to Niri. Put the binding in your configuration if the key is free. Remove it when uninstalling.

```kdl
binds {
    Mod+T repeat=false hotkey-overlay-title="Quick capture a task" { spawn "qs" "ipc" "-c" "desktop-todo" "call" "todo" "capture"; }
}
```

Press **Enter** to add the tasks, or **Esc** to cancel. Either returns focus to your previous app. The popup shares the widget’s list and keeps a separate draft. Run `qs ipc -c desktop-todo call todo status` to check readiness, capture visibility, color integration and save status.

## Using your list

| Action | How |
| --- | --- |
| Add | Type or paste one task per line. **Shift+Enter** starts another line. **Enter** or **+** adds the batch. Blank lines are ignored. Each line can contain up to 500 characters. |
| Prioritize | **Star** puts unfinished tasks first. Drag **•••** up or down within a group, or focus a checkbox and use **Alt+Up/Down**. |
| Edit | Click **••• → Edit** or press **F2** on a focused checkbox. **Enter** saves. **Esc** cancels. |
| Complete | Click the task or checkbox. Open **Completed** below the active list to review or reopen tasks. |
| Remove | Choose **••• → Remove**. **Clear done** removes finished one-time tasks. **Undo** is available for eight seconds after removal or when a completed task disappears from the list. |
| Up next | Collapse with the header arrow. Click the displayed task to check it off and advance. **Ctrl+N** expands and focuses the input when the widget has keyboard focus. |
| Focus | Choose **••• → Focus** to start a 25-minute timer. Starting another replaces it. Stop it from the timer bar or complete the task. The timer survives restarts. The Wayland widget uses `notify-send`, when available, to announce the end of an active session without the task name. |
| Customize | The sliders icon opens settings for width, maximum list height, background opacity and focus duration. The widget can follow Noctalia’s generated Kitty theme or its older `colors.json` palette. Missing palettes fall back to the built-in colors. |

### Dates and routines

Add a date or time at the end of a new task. The input previews the schedule before you submit a single task. Examples include `Submit assignment tomorrow 5pm`, `Call Sam Friday`, `Renew pass 2027-05-20 09:30`, `Read daily at 8am` and `Shop every Saturday`. Dates and times use your local clock. A time by itself applies to today. Prefix a line with a backslash to keep it literal, as in `\Call tomorrow`.

Use **••• → Schedule** to set or change a date. Enter `YYYY-MM-DD` and optionally a 24-hour time, or use **Today** or **Tomorrow**. Click **↻ Once** to cycle between once, daily and weekly. Choose **Save** to apply, or **Clear** then **Save** to remove the schedule. Overdue tasks are marked in the list. Due dates do not send notifications.

Checking off a recurring task keeps it in Completed until the next scheduled day. It then reopens automatically, including after a restart. **Clear done** preserves these routines. Use **Remove** to end one.

Changes save automatically. Finish in-progress edits before closing the app. Earlier lists open directly. The first change writes version 2 of the local file, which older builds cannot read. Back up your list before upgrading if you plan to switch back.

## Your data

The app writes plain JSON locally after changes. Anyone with read access to these files can read your tasks. Copy the appropriate file while the app is closed to back it up. To restore it, close the app and put the copy back in the same location.

| Version | Default file |
| --- | --- |
| Widget | `~/.local/share/desktop-todo/tasks.json` |
| Linux window | `~/.local/share/desktop-todo/window.json` |
| Windows window | `%LOCALAPPDATA%\desktop-todo\window.json` |
| macOS window | `~/Library/Application Support/desktop-todo/window.json` |

Linux respects `XDG_DATA_HOME`. To move a list between versions, first back up both lists, close both apps and copy the source file to the destination filename. This replaces the destination list.

If reading fails, the app leaves the original file in place and disables editing. Back it up before repairing it. If a save fails, keep the app open, fix the storage problem and click **Retry**.

## Development

From the project directory, use a virtual environment with `python -m pip install .`. Then run `python -m unittest discover -s tests -v`. On Linux, `sh tests/install.sh` checks install, update and removal in an isolated home folder. The tests use temporary lists.

To make a standalone build, install PyInstaller and run `python tools/bundle.py`. The script tests the bundled executable in an isolated folder before archiving it in `dist/`. See [the build workflow](.github/workflows/build.yml) for the dependency versions. Run `python tools/preview.py` to render the sample screenshot.

## License

Desktop Todo is available under the [MIT License](LICENSE). Packaged builds include [third-party libraries](docs/NOTICE.txt) with their own licenses.
