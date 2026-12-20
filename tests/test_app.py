import json
import os
import tempfile
import time
import unittest
from datetime import date, timedelta
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"

from PySide6.QtCore import QPointF, Qt, QUrl
from PySide6.QtQml import QQmlComponent
from PySide6.QtQuick import QQuickWindow
from PySide6.QtTest import QSignalSpy, QTest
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
        self.click("filter")
        self.click("more1")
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
        for contents in (b"\xff", b"oops", b'{"tasks":[null]}', b'{"version":3,"tasks":[]}',
                         b'{"version":2,"tasks":[{"title":"Bad","due":"2026-02-31","done":false}]}'):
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
        self.click("more1")
        self.click("edit1")
        self.assertTrue(self.item("editor1").hasActiveFocus())
        self.item("editor1").setProperty("text", "Discard")
        QTest.keyClick(self.window, Qt.Key_Escape)
        self.assertEqual(self.tasks()[1]["title"], "Repeat")
        self.click("more1")
        self.click("edit1")
        self.item("editor1").setProperty("text", "  ")
        self.click("save1")
        self.assertTrue(self.item("editor1").isVisible())
        self.assertEqual(self.tasks()[1]["title"], "Repeat")
        self.item("editor1").setProperty("text", "  New name ✓ ")
        self.click("save1")
        self.assertEqual([t["title"] for t in self.tasks()], ["Repeat", "New name ✓"])
        self.assertEqual(self.item("entry").property("text"), "Draft")
        self.click("more0")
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
        self.assertEqual(self.item("list").property("count"), 2)
        self.click("filter")
        self.assertEqual(self.item("list").property("count"), 3)
        self.click("filter")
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
        self.click("toggle1")
        self.click("filter")
        before = self.tasks()
        self.click("clearDone")
        self.assertEqual(self.tasks(), [before[1]])
        self.add("D")
        self.click("toggle0")
        self.click("action")
        before[1]["done"] = True
        self.assertEqual(self.tasks(), before + [{"title": "D", "done": False}])
        self.click("more0")
        self.click("remove0")
        self.click("more0")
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
        self.assertFalse(self.item("list").isVisible())
        self.click("filter")
        self.click("clearDone")
        self.assertEqual(self.tasks(), [])
        self.click("action")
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

    def test_compact_advances_starred_first_and_undo(self):
        self.launch()
        self.add("A\nB")
        self.click("star1")
        self.click("collapse")
        self.assertEqual(self.item("upNext").property("text"), "B")
        self.click("upNext")
        self.assertEqual(self.item("upNext").property("text"), "A")
        self.click("upNext")
        self.assertEqual(self.item("progress").property("text"), "All done")
        self.click("action")
        self.click("action")
        self.assertEqual(self.item("upNext").property("text"), "B")
        self.assertFalse(any(t["done"] for t in self.tasks()))

    def test_parse_dates_repeats_and_literal_titles(self):
        self.launch()
        self.add("Send report tomorrow 5pm\nGym today at 06:05 daily\n"
                 "Plan 2028-02-29 weekly\nBad 2027-02-29\n\\Call tomorrow\n"
                 "Read every Friday 7:30 am\nTest 99:99")
        parsed = self.tasks()
        self.assertEqual(parsed[0], {"title": "Send report", "done": False,
                                     "due": str(date.today() + timedelta(days=1)) + " 17:00"})
        self.assertEqual(parsed[1]["due"], f"{date.today()} 06:05")
        self.assertEqual(parsed[1]["repeat"], "daily")
        self.assertEqual(parsed[2]["due"], "2028-02-29")
        self.assertEqual(parsed[2]["repeat"], "weekly")
        self.assertEqual(parsed[3]["title"], "Bad 2027-02-29")
        self.assertEqual(parsed[4]["title"], "Call tomorrow")
        self.assertEqual(date.fromisoformat(parsed[5]["due"][:10]).weekday(), 4)
        self.assertTrue(parsed[5]["due"].endswith("07:30"))
        self.assertEqual(parsed[5]["repeat"], "weekly")
        self.assertEqual(parsed[6]["title"], "Test 99:99")

    def test_repeat_survives_cleanup_restart_and_reopens(self):
        self.launch()
        self.add("Run 2020-03-01 08:30 daily\nOther")
        self.click("toggle0")
        self.click("toggle0")
        self.click("filter")
        self.click("clearDone")
        self.assertEqual(len(self.tasks()), 1)
        self.assertEqual(self.tasks()[0]["resume"], str(date.today() + timedelta(days=1)) + " 08:30")
        self.window.close()
        state = json.loads(self.store.read())
        state["tasks"][0]["resume"] = f"{date.today()} 08:30"
        self.store.save(json.dumps(state))
        self.launch()
        self.assertEqual(self.tasks(), [{"title": "Run", "due": f"{date.today()} 08:30",
                                         "repeat": "daily", "done": False}])

    def test_schedule_editor_and_focus_timer(self):
        self.launch()
        self.add("A\nB")
        self.click("more0")
        self.click("date0")
        self.item("due0").setProperty("text", "2030-04-31 09:00")
        self.assertFalse(self.item("applyDate0").isEnabled())
        self.item("due0").setProperty("text", "2030-04-30 09:00")
        self.click("repeat0")
        self.click("repeat0")
        self.click("applyDate0")
        self.assertEqual(self.tasks()[0]["repeat"], "weekly")
        self.click("more0")
        self.click("focus0")
        self.assertAlmostEqual(self.tasks()[0]["endsAt"]/1000, time.time() + 1500, delta=3)
        self.window.close()
        self.launch()
        self.assertTrue(self.item("stopFocus").isVisible())
        self.click("more1")
        self.click("focus1")
        self.assertNotIn("endsAt", self.tasks()[0])
        self.assertIn("endsAt", self.tasks()[1])
        self.click("toggle1")
        self.assertFalse(self.item("stopFocus").isVisible())

    def test_drag_and_keyboard_order_persists_across_removal(self):
        self.launch()
        self.add("Alpha\nBravo\nCharlie")
        def center(name):
            item = self.item(name)
            return item.mapToScene(QPointF(item.width()/2, item.height()/2)).toPoint()
        start, end = center("more0"), center("more2")
        QTest.mousePress(self.window, Qt.LeftButton, Qt.NoModifier, start)
        for step in range(1, 11):
            QTest.mouseMove(self.window, start + (end - start) * (step / 10), 8)
        QTest.mouseRelease(self.window, Qt.LeftButton, Qt.NoModifier, end)
        QTest.qWait(100)
        self.assertEqual([t["title"] for t in self.tasks()], ["Bravo", "Charlie", "Alpha"])
        self.item("toggle1").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Up, Qt.AltModifier)
        QTest.qWait(100)
        self.assertEqual([t["title"] for t in self.tasks()], ["Charlie", "Bravo", "Alpha"])
        self.click("more0")
        self.click("remove0")
        self.click("action")
        self.window.close()
        self.launch()
        self.assertEqual(self.item("toggle0").property("text"), "Charlie")
        self.assertEqual(self.item("toggle2").property("text"), "Alpha")

    def test_capture_shares_tasks_and_preserves_desktop_draft(self):
        self.launch()
        self.item("entry").setProperty("text", "Leave this draft alone")
        self.click("collapse")
        path = Path(__file__).resolve().parents[1] / "desktop_todo/qml/QuickCapture.qml"
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(path)))
        self.assertTrue(component.isReady(), component.errorString())
        capture = component.createWithInitialProperties({"host": self.item("card")})
        overlay = QQuickWindow()
        self.addCleanup(overlay.close)
        capture.setParent(overlay)
        capture.setParentItem(overlay.contentItem())
        capture.setWidth(426)
        overlay.resize(426, 200)
        overlay.show()
        capture.activate()
        spy = QSignalSpy(capture.dismissed)
        QTest.qWait(80)
        field = find_item(capture, "entry")
        self.assertTrue(field.hasActiveFocus())
        field.setProperty("text", "Cancel this")
        QTest.keyClick(overlay, Qt.Key_Escape)
        self.assertEqual(spy.count(), 1)
        self.assertEqual(self.tasks(), [])
        self.assertEqual(field.property("text"), "")
        field.setProperty("text", "Read daily at 8am\nSend draft tomorrow 5pm")
        QTest.keyClick(overlay, Qt.Key_Return)
        QTest.qWait(80)
        self.assertEqual(spy.count(), 2)
        self.assertEqual([t["title"] for t in self.tasks()], ["Read", "Send draft"])
        self.assertEqual(self.tasks()[0]["repeat"], "daily")
        self.assertTrue(self.tasks()[0]["due"].endswith("08:00"))
        self.assertEqual(self.item("entry").property("text"), "Leave this draft alone")
        self.assertTrue(self.item("card").property("collapsed"))

    def test_focus_expiry_and_dismiss(self):
        deadline = int(time.time() * 1000) + 700
        self.store.save(json.dumps({"version": 2, "tasks": [
            {"title": "Focus", "done": False, "endsAt": deadline}
        ]}))
        self.launch()
        spy = QSignalSpy(self.item("card").focusFinished)
        self.assertTrue(spy.wait(2400))
        self.assertEqual(self.item("stopFocus").property("text"), "Dismiss")
        self.click("stopFocus")
        self.assertNotIn("endsAt", self.tasks()[0])

    def test_settings_resize_and_persist(self):
        self.launch()
        self.click("preferences")
        for setting in ["alpha", "minutes", "listHeight", "cardWidth"]:
            self.item(setting).forceActiveFocus()
            QTest.keyClick(self.window, Qt.Key_Right)
            QTest.qWait(70)
        self.click("preferences")
        self.window.close()
        self.launch()
        self.assertEqual(self.window.width(), 360)
        for key, expected in {"alpha": 91, "minutes": 30, "listHeight": 276}.items():
            self.assertEqual(self.item("card").property(key), expected)

    def test_todoist_session_preview_sync_pause_and_disconnect(self):
        from unittest.mock import patch
        from desktop_todo.qml import todoist_sync as sync
        from test_sync import FakeTodoist, remote

        def wait_for(predicate):
            for _ in range(90):
                QTest.qWait(40)
                time.sleep(0.006)  # Give the Python sync worker a turn.
                if predicate():
                    return
            self.fail("Timed out waiting for sync")

        def settings():
            return json.loads(self.store.read()).get("todoist", {})

        api = FakeTodoist()
        api.put(remote())
        with patch.object(sync.Client, "read", api.read), patch.object(sync.Client, "write", api.write), \
                patch.object(sync.Client, "call", side_effect=AssertionError("No network")):
            self.launch()
            self.add("From desktop")
            self.click("preferences")
            self.click("syncSettings")
            if self.item("rememberToken").isVisible():
                self.click("rememberToken")
            self.item("syncToken").setProperty("text", "fake-secret-sample")
            self.click("syncConnect")
            wait_for(lambda: self.item("syncConnect").property("text") == "Connect and sync")
            self.assertFalse(api.batches)
            self.assertFalse(settings())
            self.click("syncConnect")
            wait_for(lambda: settings().get("lastSync") and not settings()["dirty"])
            self.assertEqual(len(api.batches), 1)
            self.assertEqual(len(self.tasks()), 2)
            self.assertFalse(settings()["state"]["remember"])
            self.assertNotIn("fake-secret-sample", self.store.read())
            self.assertFalse(self.item("syncToken").property("text"))
            api.put(remote(title="Renamed on phone"))
            self.click("syncNow")
            wait_for(lambda: self.tasks()[1]["title"] == "Renamed on phone")
            self.click("syncPause")
            self.assertTrue(settings()["paused"])
            self.click("syncDisconnect")
            self.click("syncDisconnect")
            wait_for(lambda: not settings()["connected"])
            self.window.close()
            self.launch()
            self.assertTrue(self.item("card").property("ready"))
            self.assertEqual(len(self.tasks()), 2)
