"""Partition all declared UI cases without dropping or duplicating a case."""
import argparse
import json
from pathlib import Path
import re


def partition(source, index, count):
    if count < 1 or not 0 <= index < count:
        raise ValueError("Invalid shard index/count")
    names = re.findall(r"^    func (test\w+)\s*\(", source, re.MULTILINE)
    if not names or len(set(names)) != len(names):
        raise ValueError("Expected nonempty, unique UI test methods")
    names.sort()
    selected = names[index::count]
    if not selected:
        raise ValueError("Empty shard")
    selectors = ["HourTests"] if index == 0 else []
    selectors += ["HourUITests/HourUITests/" + name for name in selected]
    return {"index": index, "count": count, "allUI": names,
            "selectedUI": selected, "includesUnitTests": index == 0,
            "selectors": ["-only-testing:" + item for item in selectors]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--index", type=int, required=True)
    parser.add_argument("--count", type=int, required=True)
    args = parser.parse_args()
    source = Path("ios/HourUITests/HourUITests.swift").read_text()
    result = partition(source, args.index, args.count)
    output = Path("artifacts")
    output.mkdir(exist_ok=True)
    (output / "test-selection.json").write_text(json.dumps(result, indent=2) + "\n")
    (output / "test-selectors.txt").write_text("\n".join(result["selectors"]) + "\n")
    print(json.dumps(result, indent=2))
