"""Render the README screenshot with synthetic tasks, outside the live desktop."""
import os
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"
os.environ["QT_SCALE_FACTOR"] = "2"

from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQuick import QQuickView
from PySide6.QtTest import QTest

app = QGuiApplication([])
view = QQuickView()
view.setSource(QUrl.fromLocalFile(str(Path(__file__).with_name("Preview.qml"))))
view.show()
QTest.qWait(300)
output = Path(__file__).resolve().parents[1] / "docs" / "preview.png"
if view.status() != QQuickView.Ready or not view.grabWindow().save(str(output)):
    raise RuntimeError("Screenshot failed")
