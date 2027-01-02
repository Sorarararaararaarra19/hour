from pathlib import Path
import unittest
from shards import partition


class ShardCoverageTests(unittest.TestCase):
    def test_real_ui_cases_are_disjoint_and_complete(self):
        source = (Path(__file__).resolve().parents[2] / "ios/HourUITests/HourUITests.swift").read_text(encoding="utf-8")
        shards = [partition(source, index, 2) for index in range(2)]
        selected = [name for shard in shards for name in shard["selectedUI"]]
        self.assertCountEqual(selected, shards[0]["allUI"])
        self.assertEqual(len(selected), len(set(selected)))
        self.assertEqual(sum(shard["includesUnitTests"] for shard in shards), 1)
        self.assertLessEqual(abs(len(shards[0]["selectedUI"]) - len(shards[1]["selectedUI"])), 1)

    def test_invalid_selection_fails_instead_of_running_no_tests(self):
        for source, index, count in [("", 0, 1), ("    func testA() {}", 1, 2),
                                     ("    func testA() {}", -1, 2), ("    func testA() {}", 0, 0),
                                     ("    func testA() {}\n    func testA() {}", 0, 1)]:
            with self.subTest(source=source, index=index, count=count):
                with self.assertRaises(ValueError):
                    partition(source, index, count)
