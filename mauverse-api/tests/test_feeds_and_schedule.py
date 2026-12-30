import os
import sqlite3
import unittest
from contextlib import closing
from datetime import date
from unittest.mock import patch

from pydantic import ValidationError
from requests import Response

# Standalone execution uses the same dummy settings as unittest discovery.
os.environ.setdefault("SCHEDULE_DB_USER", "test")
os.environ.setdefault("SCHEDULE_DB_PASSWORD", "test")
os.environ.setdefault("DEBT_DB_USER", "test")
os.environ.setdefault("DEBT_DB_PASSWORD", "test")

from apps.database.settings import ParsingSettings
from apps.gateway.errors import UpstreamResponseError
from apps.gateway.models.schedule import ScheduleDTO
from apps.gateway.models.users import GroupName
from apps.gateway.routers.api import get_news, get_schedule, get_subgroup_info
from apps.gateway.utils.parser import ParserType, rss_parser


def feed_response(content: bytes, content_type: str = "text/xml") -> Response:
    response = Response()
    response.status_code = 200
    response._content = content
    response.headers["Content-Type"] = content_type
    return response


class NewsFeedTests(unittest.TestCase):
    def read_feed(self, response):
        with patch.object(rss_parser._http, "get", return_value=response):
            return get_news(ParserType.DEFAULT)

    def test_russian_headlines_follow_xml_or_explicit_http_encoding(self):
        channel = (
            "<rss><channel><item><title>Новости МАУ</title><link>https://example.test/1</link>"
            "<description><![CDATA[День&nbsp;науки]]></description>"
            "<pubDate>Sat, 7 Mar 2026 10:00:00 GMT</pubDate></item></channel></rss>"
        )
        cases = [
            ('<?xml version="1.0" encoding="UTF-8"?>' + channel, "utf-8", "text/xml"),
            ('<?xml version="1.0" encoding="windows-1251"?>' + channel, "cp1251", "text/xml"),
            (channel, "cp1251", "application/rss+xml; charset=windows-1251"),
            (channel, "utf-16", "text/xml; charset=iso-8859-1"),
        ]
        for body, encoding, content_type in cases:
            with self.subTest(encoding=encoding, content_type=content_type):
                result = self.read_feed(feed_response(body.encode(encoding), content_type))
                self.assertEqual(len(result), 1)
                self.assertEqual(result[0]["title"], "Новости МАУ")
                self.assertEqual(result[0]["description"], "День науки")
                self.assertEqual(result[0]["image"], "placeholder.png")

    def test_only_a_valid_empty_channel_is_an_empty_feed(self):
        self.assertEqual(self.read_feed(feed_response(b"<rss><channel/></rss>")), [])
        for body in (b"<html><body>Offline</body></html>", b"<rss><channel>", b"<rss/>"):
            with self.subTest(body=body), self.assertRaises(UpstreamResponseError):
                self.read_feed(feed_response(body))

    def test_missing_or_unparseable_item_does_not_discard_valid_siblings(self):
        item = (
            "<item><title>News</title><description>Summary</description><link>story</link>"
            "<enclosure url='photo'/><pubDate>2026-03-07</pubDate></item>"
        )
        raw = "<rss><channel><item/>" + item.replace("2026-03-07", "not a date") + item * 105
        result = self.read_feed(feed_response((raw + "</channel></rss>").encode()))
        # As in the original API, the first 100 source items are considered.
        self.assertEqual(len(result), 98)
        self.assertEqual(result[0]["image"], "photo")

    def test_rdf_feed_reads_top_level_namespaced_items(self):
        raw = b"""<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
                       xmlns="http://purl.org/rss/1.0/" xmlns:dc="http://purl.org/dc/elements/1.1/">
            <channel/><item><title>Test</title><link>story</link><description>Summary</description>
            <dc:date>2026-03-07</dc:date></item>
        </rdf:RDF>"""
        self.assertEqual(self.read_feed(feed_response(raw))[0]["title"], "Test")

    def test_all_new_feed_paths_are_validated(self):
        for setting in ("APPLICANT_URL", "CALENDAR_URL"):
            with self.subTest(setting=setting), self.assertRaises(ValidationError):
                ParsingSettings(**{setting: "missing-leading-slash"})


class TeacherScheduleTests(unittest.TestCase):
    def test_simultaneous_lessons_are_not_merged_but_shared_groups_are(self):
        # Execute the real query through the public route handler, adapting only
        # the driver's placeholders. No university credentials or network needed.
        with closing(sqlite3.connect(":memory:")) as db:
            db.executescript(
                """
                ATTACH DATABASE ':memory:' AS `1c`;
                CREATE TABLE `1c`.schedule
                    (pair_date, pair, teacher_id, disc_id, room_id, pair_type, group_id);
                CREATE TABLE `1c`.teachers (teacher_id, teacher);
                CREATE TABLE `1c`.disciplines (disc_id, disc);
                CREATE TABLE `1c`.rooms (room_id, room, bui_id);
                CREATE TABLE `1c`.buildings (bui_id);
                CREATE TABLE `1c`.`groups` (group_id, `group`);
                INSERT INTO `1c`.teachers VALUES
                    (1, 'Иванов Иван Иванович'), (2, 'Петров Петр Петрович');
                INSERT INTO `1c`.disciplines VALUES (1, 'Алгебра'), (2, 'Физика');
                INSERT INTO `1c`.buildings VALUES (1);
                INSERT INTO `1c`.rooms VALUES (1, '101', 1), (2, '102', 1);
                INSERT INTO `1c`.`groups` VALUES (1, 'А'), (2, 'Б');
                INSERT INTO `1c`.schedule VALUES
                    ('2026-03-07', 1, 1, 1, 1, 'лек', 2),
                    ('2026-03-07', 1, 1, 1, 1, 'лек', 1),
                    ('2026-03-07', 1, 1, 1, 1, 'лек', 1),
                    ('2026-03-07', 1, 1, 1, 1, 'пр', 2),
                    ('2026-03-07', 1, 1, 2, 2, 'лек', 1),
                    ('2026-03-07', 1, 2, 2, 1, 'лек', 1),
                    ('2026-03-08', 1, 1, 1, 1, 'лек', 1);
                """
            )

            def execute_fixture(_provider, sql, params):
                args = tuple(p.isoformat() if isinstance(p, date) else p for p in params)
                return db.execute(sql.replace("%s", "?"), args).fetchall()

            schedule = ScheduleDTO(
                start_date="2026-03-07",
                end_date="2026-03-07",
                teacher_first_name="Иван",
                teacher_second_name="Иванович",
                teacher_last_name="Иванов",
            )
            with patch("apps.database.queries.schedule_queries.execute_query", execute_fixture):
                rows = get_schedule(schedule)["schedules"]

        self.assertEqual(
            [(r["name"], r["room"], r["pairtype"], r["teacher"]) for r in rows],
            [
                ("Алгебра", "101", "лек", "А, Б"),
                ("Алгебра", "101", "пр", "Б"),
                ("Физика", "102", "лек", "А"),
            ],
        )
        self.assertTrue(all(r["date"] == "2026-03-07" and r["starttime"] == "09:00" for r in rows))


class SubgroupCatalogTests(unittest.TestCase):
    def test_exact_parent_relationship_not_group_name_prefix(self):
        with closing(sqlite3.connect(":memory:")) as db:
            db.executescript(
                """
                ATTACH DATABASE ':memory:' AS `1c`;
                CREATE TABLE `1c`.`groups` (UID, `group`, speciality, UID_mg, maingroup_id);
                INSERT INTO `1c`.`groups` VALUES
                    ('main', 'ИС-21', 'Информатика', '', 0),
                    ('other', 'ИС-21-10', 'Информатика', '', 0),
                    ('child1', 'ИС-21-1', 'Информатика', 'main', 1),
                    ('child2', 'Лабораторная подгруппа', 'Информатика', 'main', 1),
                    ('unrelated', 'ИС-21-10-1', 'Информатика', 'other', 2);
                """
            )

            def execute_fixture(_provider, sql, params):
                return db.execute(sql.replace("%s", "?"), params).fetchall()

            with patch("apps.database.queries.user_queries.execute_query", execute_fixture):
                result = get_subgroup_info(GroupName(group_name="ИС-21"))
                absent = get_subgroup_info(GroupName(group_name="ИС-22"))

        self.assertEqual("main", result["groupid"])
        self.assertEqual(
            {"child1", "child2"}, {child["groupid"] for child in result["subgroups"]}
        )
        self.assertEqual({"error": "Группа не найдена", "subgroups": []}, absent)
