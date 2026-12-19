import json
import os
import tempfile
import unittest
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"

from PySide6.QtCore import QPointF, Qt
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication

from desktop_todo.__main__ import Storage, load_window


def find_item(root, name):
    if root.objectName() == name:
        return root
    for child in root.childItems():
        result = find_item(child, name)
        if result is not None:
            return result
    return None


class TestWindow(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QApplication.instance() or QApplication([])
        cls.app.setQuitOnLastWindowClosed(False)

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.store = Storage(Path(self.tmp.name))

    def launch(self):
        self.engine = load_window(self.store)
        self.window = self.engine.rootObjects()[0]
        QTest.qWait(90)

    def tearDown(self):
        if hasattr(self, "window"):
            self.window.close()

    def item(self, name):
        item = find_item(self.window.contentItem(), name)
        self.assertIsNotNone(item, name)
        return item

    def click(self, name):
        item = self.item(name)
        self.assertTrue(item.isVisible())
        p = item.mapToScene(QPointF(item.width() / 2, item.height() / 2))
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, p.toPoint())
        QTest.qWait(65)

    def tasks(self):
        return json.loads(self.store.read())["tasks"]

    def test_round_trip(self):
        self.launch()
        initial = self.window.height()
        self.item("entry").setProperty("text", "   ")
        self.click("add")
        self.assertEqual(self.tasks(), [])
        self.item("entry").setProperty("text", "  Tea & <bread>  ")
        self.click("add")
        self.item("entry").setProperty("text", "Plan tomorrow ✓")
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(75)
        self.assertGreater(self.window.height(), initial)
        self.assertEqual(self.tasks()[0]["title"], "Tea & <bread>")
        self.click("toggle1")
        self.assertTrue(self.tasks()[1]["done"])
        self.click("remove1")
        self.assertEqual(len(self.tasks()), 1)
        self.click("action")
        self.assertTrue(self.tasks()[1]["done"])
        self.click("pin")
        self.assertTrue(json.loads(self.store.read())["pinned"])
        self.window.close()
        self.launch()
        self.assertEqual(self.item("progress").property("text"), "1 of 2 done")
        self.assertTrue(self.item("pin").property("checked"))
        self.click("toggle1")
        self.assertEqual(self.tasks()[1], {"title": "Plan tomorrow ✓", "done": False})

    def test_unreadable_or_future_file_is_preserved(self):
        for contents in (b"\xff", b"oops", b'{"tasks":[null]}', b'{"version":2,"tasks":[]}'):
            with self.subTest(contents=contents):
                self.store.path.write_bytes(contents)
                self.launch()
                self.assertFalse(self.item("entry").isEnabled())
                self.assertTrue(self.item("card").property("loadError"))
                self.item("card").submit()
                self.assertEqual(self.store.path.read_bytes(), contents)
                self.window.close()

    def test_failed_write_can_be_retried(self):
        self.launch()
        self.store.path.mkdir()
        self.item("entry").setProperty("text", "Recover me")
        self.click("add")
        self.assertTrue(self.item("card").property("saveFailed"))
        self.store.path.rmdir()
        self.click("action")
        self.assertFalse(self.item("card").property("saveFailed"))
        self.assertEqual(self.tasks()[0]["title"], "Recover me")
