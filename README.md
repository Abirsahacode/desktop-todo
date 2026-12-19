# Desktop Todo

An offline checklist for your desktop. Paste a list, star what matters, and hide completed tasks. Collapse it to a progress bar when you want the space back. No account or sync service required. Once installed, it runs offline.

[**Download the latest release**](https://github.com/Abirsahacode/desktop-todo/releases/latest) · [Install the Wayland widget](#wayland-widget) · [Report an issue](https://github.com/Abirsahacode/desktop-todo/issues)

<img src="docs/preview.png" width="472" alt="Desktop Todo with four sample tasks, two checked off and two remaining">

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

- **Move** the widget by dragging its header. The initial location is near the top right of the first screen.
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

## Using your list

| Action | How |
| --- | --- |
| Add tasks | Type or paste one task per line. **Shift+Enter** starts another line. Press **Enter** or click **+** to add them together. Blank lines are ignored. Each task can contain up to 500 characters. |
| Prioritize | Click the **star** to bring an unfinished task to the top. Removing the star restores the original order. |
| Edit | Click the **pencil** or press **F2** on a focused checkbox. **Enter** or the checkmark saves. **Esc** or **×** cancels the edit. |
| Complete or reopen | Click the checkbox or task text. Reopening a starred task brings it back to the top. |
| Focus on unfinished work | **Hide done** keeps completed tasks in the file. **Show done** brings them back. |
| Remove | **×** removes a task. **Clear done** removes all completed tasks, including hidden ones. Use **Undo** within eight seconds to restore the last removal. Repeat to restore earlier removals from the same sequence. |
| Collapse | Use the arrow in the header to toggle a compact progress view. **Ctrl+N** expands the list and focuses the input while the widget has keyboard focus. |

Stars, edits, completion, and the collapsed and filtered views are saved automatically. Earlier lists open without conversion. Save any in-progress edits before you close the app.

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
