"""Links to lists: deepLink (/contents) opens the list, infoLink (/details) opens its List Info sheet."""

from __future__ import annotations

import contextlib
import io
import json
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

from helpers import ROOT, load_module

remctl = load_module("remctl_list_links_test", "remctl")

import remctl_events  # noqa: E402
import remctl_mcp  # noqa: E402
import remctl_runtime  # noqa: E402

BASE = "x-apple-reminderkit://REMCDList/"


def links(object_uuid):
    return {"deepLink": f"{BASE}{object_uuid}/contents", "infoLink": f"{BASE}{object_uuid}/details"}


def store():
    """A group (1) holding Editorial (2), plus Work (3) and a Groceries list (4)."""
    db = sqlite3.connect(":memory:")
    db.row_factory = sqlite3.Row
    db.executescript("""
        CREATE TABLE ZREMCDBASELIST (
            Z_PK INTEGER PRIMARY KEY, ZNAME TEXT, ZCKIDENTIFIER TEXT, ZMARKEDFORDELETION INTEGER DEFAULT 0,
            Z_ENT INTEGER DEFAULT 3, ZISGROUP INTEGER DEFAULT 0, ZPARENTLIST INTEGER,
            ZSHOULDCATEGORIZEGROCERYITEMS INTEGER DEFAULT 0, ZGROCERYLOCALEID TEXT, ZSHAREDOWNERIDENTIFIER BLOB);
        CREATE TABLE ZREMCDBASESECTION (
            Z_PK INTEGER PRIMARY KEY, ZDISPLAYNAME TEXT, ZLIST INTEGER, ZCKIDENTIFIER TEXT,
            ZMARKEDFORDELETION INTEGER DEFAULT 0);
        CREATE TABLE ZREMCDOBJECT (
            Z_PK INTEGER PRIMARY KEY, Z_ENT INTEGER, ZLIST INTEGER, ZCKIDENTIFIER TEXT, ZDISPLAYNAME TEXT,
            ZFIRSTNAME TEXT, ZLASTNAME TEXT, ZADDRESS1 TEXT, ZSTATUS INTEGER, ZACCESSLEVEL INTEGER,
            ZMARKEDFORDELETION INTEGER DEFAULT 0);
        INSERT INTO ZREMCDBASELIST (Z_PK, ZNAME, ZCKIDENTIFIER, ZISGROUP, ZPARENTLIST, ZSHOULDCATEGORIZEGROCERYITEMS, ZGROCERYLOCALEID)
            VALUES (1, 'Writing', 'UUID-GROUP', 1, NULL, 0, NULL), (2, 'Editorial', 'UUID-2', 0, 1, 0, NULL),
                   (3, 'Work', 'UUID-3', 0, NULL, 0, NULL), (4, 'Groceries', 'UUID-4', 0, NULL, 1, 'en_US');
    """)
    return db


def run(*argv, db=store):
    """Parse argv as the CLI does, run the command on the sample store, and return (exit code, stdout, stderr)."""
    out, err, code = io.StringIO(), io.StringIO(), 0
    args = remctl.parse_cli_args(*remctl.build_parser(), list(argv))
    handler = getattr(remctl, "cmd_" + argv[0].replace("-", "_"))
    with mock.patch.object(remctl, "open_db", side_effect=db), \
            contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        try:
            handler(args)
        except SystemExit as exc:
            code = exc.code
    return code, out.getvalue(), err.getvalue()


class ListLinkFieldTests(unittest.TestCase):
    def assert_links(self, item, object_uuid):
        self.assertEqual({key: item.get(key) for key in ("deepLink", "infoLink")}, links(object_uuid))

    def assert_no_links(self, item):
        self.assertFalse({"deepLink", "infoLink"} & set(item), item)

    def test_lists_links_every_list_but_no_group(self):
        rows = {item["title"]: item for item in json.loads(run("lists", "--json")[1])}
        for title, object_uuid in (("Editorial", "UUID-2"), ("Work", "UUID-3"), ("Groceries", "UUID-4")):
            self.assert_links(rows[title], object_uuid)
        self.assertEqual(rows["Groceries"]["listType"], "groceries")
        self.assert_no_links(rows["Writing"])
        self.assert_no_links(rows["Editorial"]["group"])
        self.assert_links(rows["Writing"]["children"][0], "UUID-2")

    def test_list_info_and_group_info_carry_the_same_links(self):
        self.assert_links(json.loads(run("list-info", "Work", "--json")[1]), "UUID-3")
        group = json.loads(run("group-info", "Writing", "--json")[1])
        self.assert_no_links(group)
        self.assert_links(group["children"][0], "UUID-2")

    def test_change_receipts_and_group_rows_link_the_list(self):
        self.assert_links(remctl.group_change_summary({"id": 2, "title": "Editorial", "objectUUID": "UUID-2"}, None), "UUID-2")
        db = store()
        self.addCleanup(db.close)
        self.assert_links(remctl.list_group_stub(remctl.q_list_by_pk(db, 2)), "UUID-2")
        self.assert_no_links(remctl.list_group_stub(remctl.q_list_by_pk(db, 1)))

    def test_a_search_page_links_the_list_it_searched(self):
        with mock.patch.multiple(remctl, q_search=mock.Mock(return_value=[]), q_search_count=mock.Mock(return_value=0),
                                 preload_extras=mock.Mock(return_value=({}, {})), preload_attachments=mock.Mock(return_value={}),
                                 preload_indicators=mock.Mock(return_value={})):
            page = json.loads(run("search", "invoice", "--list", "Work", "--limit", "10", "--json")[1])
        self.assertEqual(page["list"], {"id": 3, "title": "Work", **links("UUID-3")})

    def test_show_names_the_list_the_same_way_for_a_list_and_a_group(self):
        # `show <group>` replaced `list` with an object, so a script reading
        # `.list` as a string broke when given a group name (#95).
        def store_with_reminder():
            db = store()
            db.execute(
                "CREATE TABLE ZREMCDREMINDER (Z_PK INTEGER PRIMARY KEY, ZTITLE TEXT, ZNOTES TEXT, "
                "ZCOMPLETED INTEGER DEFAULT 0, ZFLAGGED INTEGER DEFAULT 0, ZPRIORITY INTEGER DEFAULT 0, "
                "ZDUEDATE REAL, ZALLDAY INTEGER, ZCOMPLETIONDATE REAL, ZCREATIONDATE REAL, ZPARENTREMINDER INTEGER, "
                "ZLIST INTEGER, ZICSURL TEXT, ZCKIDENTIFIER TEXT, ZMARKEDFORDELETION INTEGER DEFAULT 0, "
                "ZACCOUNT INTEGER DEFAULT 1)")
            for column in ("ZREMINDER2", "ZREMINDER4", "ZURL", "ZFREQUENCY", "ZINTERVAL", "ZOCCURRENCECOUNT", "ZENDDATE", "ZDAYSOFTHEWEEK",
                           "ZDAYSOFTHEMONTH", "ZMONTHSOFTHEYEAR", "ZDAYSOFTHEYEAR", "ZWEEKSOFTHEYEAR", "ZSETPOSITIONS"):
                db.execute(f"ALTER TABLE ZREMCDOBJECT ADD COLUMN {column}")
            db.execute("INSERT INTO ZREMCDREMINDER (Z_PK, ZTITLE, ZLIST, ZCKIDENTIFIER) VALUES (1, 'Draft', 2, 'REM-1')")
            return db

        with mock.patch.multiple(remctl, preload_extras=mock.Mock(return_value=({1: 0}, {1: []})),
                                 preload_attachments=mock.Mock(return_value={}),
                                 preload_indicators=mock.Mock(return_value={})):
            [from_list] = json.loads(run("show", "Editorial", "--json", db=store_with_reminder)[1])
            [from_group] = json.loads(run("show", "Writing", "--json", db=store_with_reminder)[1])
        self.assertEqual((from_list["list"], from_group["list"]), ("Editorial", "Editorial"))
        self.assertEqual(from_group["listDetails"], {"id": 2, "title": "Editorial", "objectUUID": "UUID-2", **links("UUID-2")})
        self.assertEqual(from_group["group"], {"id": 1, "title": "Writing", "objectUUID": "UUID-GROUP"})

    def test_smart_lists_have_no_list_links(self):
        self.assert_no_links(remctl.smart_list_to_dict({
            "Z_PK": 9, "ZNAME": "Flagged", "ZCKIDENTIFIER": "SMART", "ZSMARTLISTTYPE": remctl.CUSTOM_SMART_LIST_TYPE,
            "ZFILTERDATA": None}))


class ListLinkCommandTests(unittest.TestCase):
    def test_prints_both_links_by_name_or_id(self):
        expected = {"id": 3, "title": "Work", **links("UUID-3")}
        for target in (["Work"], ["--list-id", "3"]):
            self.assertEqual(json.loads(run("list-link", *target, "--json")[1]), expected)
        text = run("list-link", "Work")[1]
        self.assertIn(links("UUID-3")["deepLink"], text)
        self.assertIn(links("UUID-3")["infoLink"], text)

    def test_refuses_a_group_and_an_unknown_list(self):
        for target, code in (("Writing", "list_is_group"), ("Nope", "list_not_found")):
            exit_code, out, err = run("list-link", target, "--json")
            self.assertEqual((exit_code, out, json.loads(err)["code"]), (1, "", code))

    def test_runs_in_the_capability_host(self):
        self.assertIn("list-link", remctl_runtime.HOSTED_COMMANDS)


class ListLinkBudgetTests(unittest.TestCase):
    def rows(self, count):
        return {"items": [{"id": i, "title": f"List {i}", "notes": "x" * 300, "objectUUID": f"U{i}", **links(f"U{i}")}
                          for i in range(count)], "count": count}

    def test_links_are_dropped_before_any_list(self):
        out = remctl_mcp._within_budget(self.rows(110))
        self.assertEqual(len(out["items"]), 110)
        self.assertNotIn("truncated", out)
        self.assertNotIn("deepLink", out["items"][0])
        self.assertIn("get_list", out["resultBudget"]["hint"])
        self.assertLessEqual(remctl_mcp._json_size(out), remctl_mcp.RESULT_BYTE_LIMIT)

    def test_a_result_that_still_does_not_fit_is_cut_as_before(self):
        out = remctl_mcp._within_budget(self.rows(300))
        self.assertTrue(out["truncated"])
        self.assertLess(len(out["items"]), 300)
        self.assertIn("get_list", out["resultBudget"]["hint"])

    def test_reminder_links_stay(self):
        reminder = {"id": 1, "notes": "x" * 300, "deepLink": "x-apple-reminderkit://REMCDReminder/A"}
        out = remctl_mcp._within_budget({"items": [reminder] * 300, "count": 300})
        self.assertEqual(out["items"][0]["deepLink"], reminder["deepLink"])


class ListLinkEventTests(unittest.TestCase):
    def test_a_baseline_without_links_is_not_a_list_change(self):
        before = {"lists": [{"id": 3, "title": "Work", "objectUUID": "UUID-3"}]}
        after = {"lists": [{"id": 3, "title": "Work", "objectUUID": "UUID-3", **links("UUID-3")}]}
        self.assertEqual(remctl_events.changes(before, after, "list.updated", {}, 0, 1), [])
        after["lists"][0]["title"] = "Job"
        [event] = remctl_events.changes(before, after, "list.updated", {}, 0, 1)
        self.assertEqual((event["data"]["changed_fields"], event["data"]["url"]), (["title"], links("UUID-3")["deepLink"]))


class BridgeListIdentifierTests(unittest.TestCase):
    @unittest.skipUnless(sys.platform == "darwin" and shutil.which("swiftc"), "requires macOS Swift")
    def test_the_bridge_reads_a_list_uuid_from_each_link(self):
        bridge = (ROOT / "remctl-bridge.swift").read_text()
        start = bridge.index("func normalizedReminderKitListIdentifier(")
        function = bridge[start:bridge.index("\n}\n", start) + 3]
        identifier = "BF0264C3-F5F2-4831-A1FA-AF9A16766248"
        url = BASE + identifier
        inputs = [identifier, url, url + "/contents", url + "/details", url.lower() + "/CONTENTS", f" {url}/details\n"]
        with tempfile.TemporaryDirectory() as tmp:
            source, binary = Path(tmp, "main.swift"), Path(tmp, "links")
            source.write_text("import Foundation\n" + function
                              + "for raw in CommandLine.arguments.dropFirst() { print(normalizedReminderKitListIdentifier(raw)) }\n")
            subprocess.run(["swiftc", str(source), "-o", str(binary)], check=True, capture_output=True)
            out = subprocess.run([str(binary), *inputs], check=True, capture_output=True, text=True).stdout.splitlines()
        self.assertEqual([line.upper() for line in out], [identifier] * len(inputs))


if __name__ == "__main__":
    unittest.main()
