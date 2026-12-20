import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from PySide6.QtCore import (
    QIODevice, QLockFile, QObject, QSaveFile, QStandardPaths, QUrl, Slot,
    QRunnable, QThreadPool, Signal,
)
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuick import QQuickWindow
from PySide6.QtWidgets import QApplication, QMessageBox

from desktop_todo.qml.todoist_sync import handle_json


class SyncJob(QRunnable):
    def __init__(self, payload, storage):
        super().__init__()
        self.payload = payload
        self.storage = storage

    def run(self):
        self.storage.synchronized.emit(handle_json(self.payload, "window"))


class Storage(QObject):
    """Keep the window's list separate from a running Quickshell widget."""

    def __init__(self, folder: Path):
        super().__init__()
        self.path = folder / "window.json"

    synchronized = Signal(str)

    @Slot(str)
    def synchronize(self, payload):
        QThreadPool.globalInstance().start(SyncJob(payload, self))

    @Slot(result="QVariant")
    def read(self):
        try:
            return self.path.read_text(encoding="utf-8")
        except FileNotFoundError:
            return '{"tasks":[]}'
        except (OSError, UnicodeError):
            return None

    @Slot(str, result=bool)
    def save(self, text):
        file = QSaveFile(str(self.path))
        data = text.encode("utf-8")
        return (file.open(QIODevice.WriteOnly)
                and file.write(data) == len(data) and file.commit())


def load_window(storage):
    engine = QQmlApplicationEngine()
    engine.setInitialProperties({"storage": storage})
    engine.load(QUrl.fromLocalFile(str(Path(__file__).parent / "qml" / "Window.qml")))
    if not engine.rootObjects() or not isinstance(engine.rootObjects()[0], QQuickWindow):
        raise RuntimeError("Failed to load the Desktop Todo interface.")
    return engine


def run(app, folder, smoke):
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    lock = QLockFile(str(folder / "window.lock"))
    if not lock.tryLock(0):
        raise RuntimeError("Desktop Todo is already open or its data folder is locked.")
    storage = Storage(folder)
    engine = load_window(storage)
    if smoke:
        win = engine.rootObjects()[0]
        app.processEvents()
        card = win.findChild(QObject, "card")
        if not card or not card.property("ready"):
            return 1
        win.findChild(QObject, "entry").setProperty("text", "Smoke test")
        card.submit()
        return 0 if "Smoke test" in storage.read() else 1
    return app.exec()


def main():
    app = QApplication(sys.argv)
    app.setApplicationName("desktop-todo")
    app.setApplicationDisplayName("Desktop Todo")
    if "--smoke-test" in sys.argv:
        with TemporaryDirectory() as tmp:
            return run(app, Path(tmp), True)
    try:
        folder = QStandardPaths.writableLocation(QStandardPaths.AppLocalDataLocation)
        return run(app, Path(folder), False)
    except (RuntimeError, OSError) as error:
        QMessageBox.warning(None, "Desktop Todo", str(error))
        return 1


if __name__ == "__main__":
    sys.exit(main())
