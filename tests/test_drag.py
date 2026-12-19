import os
import unittest
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"

from PySide6.QtCore import QPoint, QPointF, Qt, QUrl
from PySide6.QtQml import QQmlComponent, QQmlEngine
from PySide6.QtQuick import QQuickWindow
from PySide6.QtTest import QSignalSpy, QTest
from PySide6.QtWidgets import QApplication


class TestDrag(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QApplication.instance() or QApplication([])
        cls.app.setQuitOnLastWindowClosed(False)

    def setUp(self):
        self.window = QQuickWindow()
        self.window.resize(800, 500)
        self.addCleanup(self.window.close)
        self.engine = QQmlEngine()
        path = Path(__file__).resolve().parents[1] / "desktop_todo/qml/TodoCard.qml"
        self.component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(path)))
        self.assertTrue(self.component.isReady(), self.component.errorString())
        self.card = self.component.create()
        self.card.setParent(self.window)
        self.card.setParentItem(self.window.contentItem())
        self.card.setPosition(QPointF(120, 100))
        self.card.moveTo.connect(self.place)
        self.drops = QSignalSpy(self.card.moved)
        self.window.show()
        QTest.qWait(60)

    def place(self, x, y):
        self.card.setPosition(QPointF(
            max(0, min(x, self.window.width() - self.card.width())),
            max(0, min(y, self.window.height() - self.card.height())),
        ))

    def test_pointer_offset_survives_fast_moves_edges_and_reversals(self):
        grab = QPoint(160, 26)
        start = self.card.position().toPoint() + grab
        QTest.mousePress(self.window, Qt.LeftButton, Qt.NoModifier, start)
        for x, y in [(128, 104), (303, 159), (315, 150), (315, 150),
                     (0, 0), (270, 201), (122, 103)]:
            QTest.mouseMove(self.window, QPoint(x, y) + grab, 1)
            self.assertEqual(self.card.position(), QPointF(x, y))
        QTest.mouseMove(self.window, QPoint(795, 495))
        self.assertEqual(self.card.x() + self.card.width(), self.window.width())
        self.assertEqual(self.card.y() + self.card.height(), self.window.height())
        self.assertEqual(self.drops.count(), 0)
        QTest.mouseRelease(self.window, Qt.LeftButton, Qt.NoModifier, start)
        self.assertEqual(self.card.position(), QPointF(120, 100))
        self.assertEqual(self.drops.count(), 1)

    def test_one_pixel_steps_never_accumulate_drift(self):
        start = QPoint(181, 125)
        QTest.mousePress(self.window, Qt.LeftButton, Qt.NoModifier, start)
        for dx in range(3, 103):
            pointer = start + QPoint(dx, dx // 2)
            QTest.mouseMove(self.window, pointer, 1)
            self.assertEqual(self.card.position(), QPointF(120 + dx, 100 + dx // 2))
        QTest.mouseRelease(self.window, Qt.LeftButton, Qt.NoModifier, pointer)
        self.assertEqual(self.drops.count(), 1)

    def test_click_and_small_tremor_do_not_move_or_save(self):
        start = QPoint(260, 125)
        QTest.mousePress(self.window, Qt.LeftButton, Qt.NoModifier, start)
        QTest.mouseMove(self.window, start + QPoint(1, 1))
        QTest.mouseRelease(self.window, Qt.LeftButton, Qt.NoModifier, start)
        self.assertEqual(self.card.position(), QPointF(120, 100))
        self.assertEqual(self.drops.count(), 0)
