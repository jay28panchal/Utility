#!/usr/bin/env python3
"""
Enhanced EIS data report generator.

Parses one or more EIS .txt files/directories and prints grouped reports for
AQI, LSD, MicroPost, Node, and Motion data. Directories are scanned
recursively.
"""

import glob
import json
import os
import re
import sys
from collections import defaultdict


def parse_file(filepath):
    """Parse JSON objects from file (handles concatenated JSON objects)."""
    try:
        with open(filepath, "r", encoding="utf-8") as file:
            content = file.read()

        fixed = re.sub(r"}\s*{", "},{", content.strip().replace("'", '"'))
        if not fixed:
            return []

        try:
            objs = json.loads("[" + fixed + "]")
        except Exception as e:
            print("JSON parse error in {}: {}".format(filepath, e), file=sys.stderr)
            return []

        # Keep only dict records and trim string fields like the original tool.
        for o in objs:
            if isinstance(o, dict):
                for k, v in list(o.items()):
                    if isinstance(v, str):
                        o[k] = v.strip()
        return [o for o in objs if isinstance(o, dict)]
    except IOError:
        print("File not found: {}".format(filepath), file=sys.stderr)
    except Exception as e:
        print("Error processing {}: {}".format(filepath, e), file=sys.stderr)
    return []


def detect_data_type(entry):
    """Detect the type of data based on keys present."""
    keys = set(entry.keys())
    type_code = str(entry.get("typeCode", "")).upper()

    if type_code == "MOTION" or {
        "motionValue",
        "motionSensor",
        "motion_count",
        "motionCount",
    } & keys:
        return "MOTION"
    if "aggregateType" in keys and "co2Value" in keys:
        return "AQI"
    if "lsd1_0" in keys or "lsd2_0" in keys:
        return "LSD"
    if "microPost" in keys:
        return "MICROPOST"
    if "nodeState" in keys or "NodeState" in keys:
        return "NODE"
    return "UNKNOWN"


def _to_int(value, default=0):
    try:
        return int(float(value))
    except (ValueError, TypeError):
        return default


def _to_float(value, default="—"):
    try:
        return float(value)
    except (ValueError, TypeError):
        return default


def _clean_number(value):
    if value is None:
        return "—"
    try:
        fval = float(value)
        if fval.is_integer():
            return int(fval)
        return fval
    except (ValueError, TypeError):
        return value


def _timestamp(entry, *keys):
    for key in keys:
        if key in entry:
            return _to_int(entry.get(key), 0)
    return 0


def format_aqi_report(data):
    """Format AQI sensor data report."""
    macs = defaultdict(lambda: defaultdict(list))
    for entry in data:
        mac = str(entry.get("sensorMac", "?")).upper()
        agg_type = str(entry.get("aggregateType", "")).upper() or "UNKNOWN"
        timestamp = _timestamp(entry, "timestamp")
        if timestamp:
            macs[mac][agg_type].append(entry)

    total = sum(len(entries) for agg in macs.values() for entries in agg.values())
    print("================================================================================")
    print(" AIR QUALITY SENSOR REPORT")
    print("================================================================================")
    print("Total records : {}".format(total))
    print("Unique MACs   : {}".format(len(macs)))

    for mac in sorted(macs):
        print("\nMAC → {}".format(mac))
        print("────────────────────────────────────────────────────────────────────────────────")
        for agg_type in sorted(macs[mac], key=lambda x: (x != "AVG", x)):
            entries = sorted(macs[mac][agg_type], key=lambda e: _timestamp(e, "timestamp"))
            print("\n[{}] → {} points".format(agg_type, len(entries)))
            print("  Timestamp     Diff  CO₂  Temp   RH   PM2.5  VOC")
            print("  ─────────────  ─────  ────  ─────  ────  ───────  ───")
            prev = None
            for e in entries:
                ts = _timestamp(e, "timestamp")
                diff = 0 if prev is None else ts - prev
                prev = ts
                print(
                    "  {:13} +{:4}s {:>4} {:>5} {:>4}% {:>6} {:>4}".format(
                        ts,
                        diff,
                        _clean_number(e.get("co2Value", "—")),
                        _clean_number(e.get("tmpValue", "—")),
                        _clean_number(e.get("rhmValue", "—")),
                        _clean_number(e.get("pm25Value", "—")),
                        _clean_number(e.get("vocValue", "—")),
                    )
                )
    print("\n================================================================================\n")


def format_lsd_report(data):
    """Format LSD (Light Sensor Data) report."""
    macs = defaultdict(list)
    for entry in data:
        mac = str(entry.get("mac_address", "?")).upper()
        timestamp = _timestamp(entry, "timeStamp")
        if timestamp:
            macs[mac].append(entry)

    total = sum(len(v) for v in macs.values())
    print("================================================================================")
    print(" LIGHT SENSOR DATA (LSD) REPORT")
    print("================================================================================")
    print("Total records : {}".format(total))
    print("Unique MACs   : {}".format(len(macs)))

    for mac in sorted(macs):
        entries = sorted(macs[mac], key=lambda e: _timestamp(e, "timeStamp"))
        print("\nMAC → {}".format(mac))
        print("────────────────────────────────────────────────────────────────────────────────")
        print("\n{} records".format(len(entries)))
        print("  Timestamp     Diff   LSD1_0  LSD1_1  LSD2_0  LSD2_1")
        print("  ─────────────  ─────  ──────  ──────  ──────  ──────")
        prev = None
        for e in entries:
            ts = _timestamp(e, "timeStamp")
            diff = 0 if prev is None else ts - prev
            prev = ts
            print(
                "  {:13} +{:4}s {:>3} {:>3} {:>3} {:>3}".format(
                    ts,
                    diff,
                    e.get("lsd1_0", "—"),
                    e.get("lsd1_1", "—"),
                    e.get("lsd2_0", "—"),
                    e.get("lsd2_1", "—"),
                )
            )
    print("\n================================================================================\n")


def format_micropost_report(data):
    """Format MicroPost data report."""
    macs = defaultdict(list)
    for entry in data:
        mac = str(entry.get("mac_address", "?")).upper()
        timestamp = _timestamp(entry, "timeStamp")
        if timestamp:
            macs[mac].append(entry)

    total = sum(len(v) for v in macs.values())
    print("================================================================================")
    print(" MICRO POST REPORT")
    print("================================================================================")
    print("Total records : {}".format(total))
    print("Unique MACs   : {}".format(len(macs)))

    for mac in sorted(macs):
        entries = sorted(macs[mac], key=lambda e: _timestamp(e, "timeStamp"))
        print("\nMAC → {}".format(mac))
        print("────────────────────────────────────────────────────────────────────────────────")
        print("\n{} micro posts".format(len(entries)))
        print("  Timestamp     Diff   MicroPost")
        print("  ─────────────  ─────  ─────────")
        prev = None
        for e in entries:
            ts = _timestamp(e, "timeStamp")
            diff = 0 if prev is None else ts - prev
            prev = ts
            print("  {:13} +{:4}s {}".format(ts, diff, e.get("microPost", "—")))
    print("\n================================================================================\n")


def format_node_report(data):
    """Format Node state data report."""
    macs = defaultdict(list)
    for entry in data:
        mac = str(entry.get("mac_address") or entry.get("sensorMac") or "?").upper()
        timestamp = _timestamp(entry, "timeStamp", "timestamp")
        if timestamp:
            macs[mac].append(entry)

    total = sum(len(v) for v in macs.values())
    print("================================================================================")
    print(" NODE STATE REPORT")
    print("================================================================================")
    print("Total records : {}".format(total))
    print("Unique MACs   : {}".format(len(macs)))

    for mac in sorted(macs):
        entries = sorted(macs[mac], key=lambda e: _timestamp(e, "timeStamp", "timestamp"))
        print("\nMAC → {}".format(mac))
        print("────────────────────────────────────────────────────────────────────────────────")
        print("\n{} state changes".format(len(entries)))
        print("  Timestamp     Diff   NodeState  TypeCode")
        print("  ─────────────  ─────  ─────────  ────────")
        prev = None
        for e in entries:
            ts = _timestamp(e, "timeStamp", "timestamp")
            diff = 0 if prev is None else ts - prev
            prev = ts
            node_state = e.get("nodeState", e.get("NodeState", "—"))
            type_code = e.get("typeCode", "")
            print("  {:13} +{:4}s {:>2} {}".format(ts, diff, node_state, type_code))
    print("\n================================================================================\n")


def format_motion_report(data):
    """Format Motion sensor data report."""
    macs = defaultdict(list)
    for entry in data:
        mac = str(entry.get("mac_address") or entry.get("sensorMac") or "?").upper()
        timestamp = _timestamp(entry, "timeStamp", "timestamp", "lastUpdateTime")
        if timestamp:
            macs[mac].append(entry)

    total = sum(len(v) for v in macs.values())
    print("================================================================================")
    print(" MOTION SENSOR REPORT")
    print("================================================================================")
    print("Total records : {}".format(total))
    print("Unique MACs   : {}".format(len(macs)))

    for mac in sorted(macs):
        entries = sorted(macs[mac], key=lambda e: _timestamp(e, "timeStamp", "timestamp", "lastUpdateTime"))
        print("\nMAC → {}".format(mac))
        print("────────────────────────────────────────────────────────────────────────────────")
        print("\n{} motion events".format(len(entries)))
        print("  Timestamp     Diff   Motion Value  Motion Count  TypeCode")
        print("  ─────────────  ─────  ────────────  ────────────  ────────")
        prev = None
        for e in entries:
            ts = _timestamp(e, "timeStamp", "timestamp", "lastUpdateTime")
            diff = 0 if prev is None else ts - prev
            prev = ts

            motion_value = e.get("motionValue", e.get("motionSensor", "—"))
            if isinstance(motion_value, bool):
                motion_value = "1" if motion_value else "0"
            elif str(motion_value) in ("True", "true"):
                motion_value = "1"
            elif str(motion_value) in ("False", "false"):
                motion_value = "0"

            motion_count = e.get("motion_count", e.get("motionCount", "—"))
            type_code = e.get("typeCode", "")
            print("  {:13} +{:4}s {:>12} {:>13}  {}".format(ts, diff, motion_value, motion_count, type_code))
    print("\n================================================================================\n")


def collect_txt_files(paths):
    """Recursively collect all .txt files from given paths (files, globs, or directories)."""
    files = []
    for path in paths:
        if os.path.isfile(path) and path.lower().endswith(".txt"):
            files.append(path)
        elif os.path.isdir(path):
            for root, _dirs, dirfiles in os.walk(path):
                for f in dirfiles:
                    if f.lower().endswith(".txt"):
                        files.append(os.path.join(root, f))
        else:
            expanded = glob.glob(path, recursive=True)
            for exp in expanded:
                if os.path.isfile(exp) and exp.lower().endswith(".txt"):
                    files.append(exp)
    return sorted(set(files))


def main():
    if len(sys.argv) < 2:
        print("Usage: python3 report_generator.py <path1> [path2] ...")
        print("  Paths can be files, directories (recursive), or glob patterns like 'data/**/*.txt'")
        print("Examples:")
        print("  python3 report_generator.py data/")
        print("  python3 report_generator.py *.txt")
        print("  python3 report_generator.py logs/ sensor_data.txt")
        sys.exit(1)

    files = collect_txt_files(sys.argv[1:])
    if not files:
        print("No .txt files found in the provided paths.", file=sys.stderr)
        sys.exit(1)

    print("Found {} .txt file(s) to process...\n".format(len(files)))
    for f in files:
        print("  → {}".format(f))
    print("\nProcessing...\n")

    data_by_type = defaultdict(list)
    for filepath in files:
        entries = parse_file(filepath)
        for entry in entries:
            data_type = detect_data_type(entry)
            data_by_type[data_type].append(entry)

    if data_by_type["AQI"]:
        format_aqi_report(data_by_type["AQI"])
    if data_by_type["LSD"]:
        format_lsd_report(data_by_type["LSD"])
    if data_by_type["MICROPOST"]:
        format_micropost_report(data_by_type["MICROPOST"])
    if data_by_type["NODE"]:
        format_node_report(data_by_type["NODE"])
    if data_by_type["MOTION"]:
        format_motion_report(data_by_type["MOTION"])
    if data_by_type["UNKNOWN"]:
        print("Warning: {} records with unknown format were skipped.".format(len(data_by_type["UNKNOWN"])))


if __name__ == "__main__":
    main()
