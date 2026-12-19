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

    def add(self, text):
        self.item("entry").setProperty("text", text)
        self.click("add")

    def test_edit_and_cancel_preserve_duplicate_titles_and_draft(self):
        self.launch()
        self.add("Repeat")
        self.add("Repeat")
        self.item("entry").setProperty("text", "Draft")
        self.click("edit1")
        self.assertTrue(self.item("editor1").hasActiveFocus())
        self.item("editor1").setProperty("text", "Discard")
        QTest.keyClick(self.window, Qt.Key_Escape)
        self.assertEqual(self.tasks()[1]["title"], "Repeat")
        self.click("edit1")
        self.item("editor1").setProperty("text", "  ")
        self.click("save1")
        self.assertTrue(self.item("editor1").isVisible())
        self.assertEqual(self.tasks()[1]["title"], "Repeat")
        self.item("editor1").setProperty("text", "  New name ✓ ")
        self.click("save1")
        self.assertEqual([t["title"] for t in self.tasks()], ["Repeat", "New name ✓"])
        self.assertEqual(self.item("entry").property("text"), "Draft")
        self.click("edit0")
        self.item("editor0").setProperty("text", "Changed")
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.tasks()[0]["title"], "Changed")

    def test_priority_completion_filter_and_restore(self):
        self.launch()
        for title in ["A", "B", "C"]:
            self.add(title)
        self.click("star2")
        self.assertEqual(self.item("toggle0").property("text"), "C")
        self.assertTrue(self.tasks()[2]["starred"])
        self.click("toggle0")
        self.assertEqual(self.item("toggle0").property("text"), "A")
        self.assertTrue(self.tasks()[2]["done"])
        self.click("filter")
        self.assertEqual(self.item("list").property("count"), 2)
        self.assertEqual(len(self.tasks()), 3)
        self.window.close()
        self.launch()
        self.assertEqual(self.item("list").property("count"), 2)
        self.click("filter")
        self.click("toggle2")
        self.assertEqual(self.item("toggle0").property("text"), "C")
        self.click("star0")
        self.assertEqual(self.item("toggle0").property("text"), "A")
        self.assertEqual(self.item("toggle2").property("text"), "C")

    def test_clear_and_undo_keep_new_tasks_and_original_order(self):
        self.launch()
        for title in ["A", "B", "C"]:
            self.add(title)
        self.click("toggle0")
        self.click("toggle2")
        before = self.tasks()
        self.click("clearDone")
        self.assertEqual(self.tasks(), [before[1]])
        self.add("D")
        self.click("toggle0")
        self.click("action")
        before[1]["done"] = True
        self.assertEqual(self.tasks(), before + [{"title": "D", "done": False}])
        self.click("remove0")
        self.click("remove0")
        self.click("action")
        self.click("action")
        self.assertEqual(self.tasks()[:3], before)

    def test_collapsed_view_restores_and_shortcut_reopens(self):
        self.launch()
        self.add("Remember")
        self.click("collapse")
        self.assertLess(self.window.height(), 80)
        self.assertFalse(self.item("entry").isVisible())
        self.window.close()
        self.launch()
        self.assertFalse(self.item("entry").isVisible())
        self.window.requestActivate()
        QTest.qWait(50)
        QTest.keyClick(self.window, Qt.Key_N, Qt.ControlModifier)
        QTest.qWait(50)
        self.assertTrue(self.item("entry").hasActiveFocus())
        self.assertTrue(self.item("entry").isVisible())
        self.assertEqual(self.tasks()[0]["title"], "Remember")

    def test_legacy_data_all_done_hidden_and_undo(self):
        self.store.path.write_text('{"tasks":[{"title":"Old","done":true}]}')
        self.launch()
        self.click("filter")
        self.assertFalse(self.item("list").isVisible())
        self.click("clearDone")
        self.assertEqual(self.tasks(), [])
        self.click("action")
        self.click("filter")
        self.assertTrue(self.item("toggle0").property("checked"))
        self.assertEqual(self.tasks(), [{"title": "Old", "done": True}])

    def test_paste_batch_shift_enter_and_length_guard(self):
        self.launch()
        self.click("entry")
        self.app.clipboard().setText("  First\r\n\nSecond\nThird")
        QTest.keyClick(self.window, Qt.Key_V, Qt.ControlModifier)
        QTest.qWait(50)
        self.assertEqual(self.item("batchCount").property("text"), "Add 3")
        self.assertEqual(self.tasks(), [])
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(50)
        self.assertEqual([t["title"] for t in self.tasks()], ["First", "Second", "Third"])
        QTest.keyClick(self.window, Qt.Key_A)
        QTest.keyClick(self.window, Qt.Key_Return, Qt.ShiftModifier)
        QTest.keyClick(self.window, Qt.Key_B)
        self.assertEqual(len(self.tasks()), 3)
        self.click("add")
        self.assertEqual([t["title"] for t in self.tasks()][-2:], ["a", "b"])
        long_text = "ok\n" + "x" * 501
        self.item("entry").setProperty("text", long_text)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(len(self.tasks()), 5)
        self.assertEqual(self.item("entry").property("text"), long_text)

    def test_long_list_star_from_bottom_and_keyboard_edit(self):
        self.launch()
        self.add("\n".join(f"Task {n}" for n in range(45)))
        QTest.qWait(100)
        self.assertLessEqual(self.item("list").height(), 246)
        self.item("list").positionViewAtEnd()
        QTest.qWait(100)
        self.click("star44")
        self.assertEqual(self.item("toggle0").property("text"), "Task 44")
        self.item("toggle0").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_F2)
        self.assertTrue(self.item("editor0").hasActiveFocus())
        self.item("editor0").setProperty("text", "Focus")
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.tasks()[44], {"title": "Focus", "done": False, "starred": True})
        self.click("toggle0")
        self.assertTrue(self.tasks()[44]["done"])
        self.assertFalse(self.item("toggle0").property("checked"))
