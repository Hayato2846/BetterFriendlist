"""Generate offline BetterFriendlist IANA rules from a pinned python/tzdata wheel.

Run from the repository root with Python 3.11+:
    python tools/BFL-GenerateTimeZones.py /path/to/tzdata-2026.6-py2.py3-none-any.whl

The data in the wheel's zoneinfo directory comes from the public-domain IANA
Time Zone Database. No code or locale resources from the wheel are shipped.
"""

import argparse
import io
import re
import struct
from datetime import datetime, timezone
from pathlib import Path
from zipfile import ZipFile
from zoneinfo import ZoneInfo


START = int(datetime(2000, 1, 1, tzinfo=timezone.utc).timestamp())
STOP = int(datetime(2051, 1, 1, tzinfo=timezone.utc).timestamp())
OUTPUT = Path("BetterFriendlist_Interactions/Data/TimeZones.lua")
DAY = 86400
ZONE_PATH = "tzdata/zoneinfo/"


def explicit_transitions(data: bytes) -> list[int]:
    """Read the UTC instants from the second (64-bit) TZif block."""
    def counts(position):
        assert data[position:position + 4] == b"TZif"
        return struct.unpack_from(">6I", data, position + 20)

    assert data[4:5] in (b"2", b"3", b"4"), "Expected a TZif file with 64-bit times"
    utc, std, leaps, times, types, chars = counts(0)
    second = 44 + 5 * times + 6 * types + chars + 8 * leaps + std + utc
    time_count = counts(second)[3]
    return list(struct.unpack_from(f">{time_count}q", data, second + 44))


def rule_for(raw: bytes, zone_id: str) -> tuple[int, ...]:
    zone = ZoneInfo.from_file(io.BytesIO(raw), zone_id)

    def offset_at(utc):
        seconds = int(datetime.fromtimestamp(utc, timezone.utc).astimezone(zone).utcoffset().total_seconds())
        if seconds % 60:
            raise ValueError(f"{zone_id} has a sub-minute UTC offset inside the supported range")
        return seconds // 60

    offset = offset_at(START)
    rule = [offset]
    times = explicit_transitions(raw)
    for utc in times:
        if START < utc < STOP:
            following = offset_at(utc)
            if following != offset:
                rule.extend((utc - START, following))
                offset = following

    # TZif's POSIX footer recurs after the last explicit transition. ZoneInfo
    # applies it. Check once a day and find the exact UTC second when it changes.
    low = max(START, times[-1] if times else START)
    while low < STOP - 1:
        high = min(STOP - 1, low + DAY)
        following = offset_at(high)
        if following != offset:
            left, right = low, high
            while right - left > 1:
                middle = (left + right) // 2
                if offset_at(middle) == offset:
                    left = middle
                else:
                    right = middle
            rule.extend((right - START, following))
            offset = following
        low = high
    return tuple(rule)


def pack_rules(rules: dict[tuple[int, ...], int]) -> tuple[str, str]:
    """Encode each change as a two-byte index into the shared table of deltas."""
    dictionary = {}
    rows = []
    for rule in rules:
        previous = 0
        row = [f"{rule[0]}:"]
        for instant, offset in zip(rule[1::2], rule[2::2], strict=True):
            change = f"{instant - previous:010d}{offset:+04d}"
            if instant <= previous or len(change) != 14:
                raise ValueError(f"Unrepresentable time zone change: {change}")
            previous = instant
            index = dictionary.setdefault(change, len(dictionary))
            if index >= 64 * 64:
                raise ValueError("Time zone dictionary exceeds the two-byte encoding")
            row.append(chr(48 + index // 64) + chr(48 + index % 64))
        rows.append("".join(row))
    return "".join(dictionary), "\n".join(rows)


def generate(wheel: Path) -> str:
    with ZipFile(wheel) as archive:
        source = archive.read(ZONE_PATH + "tzdata.zi").decode("utf-8").splitlines()
        version = re.fullmatch(r"# version (\d{4}[a-z])", source[0]).group(1)
        if version != "2026f":
            raise ValueError(f"Expected pinned IANA version 2026f, got {version}")

        canonical, links = set(), {}
        for line in source:
            parts = line.split()
            if parts and parts[0] == "Z":
                canonical.add(parts[1])
            elif parts and parts[0] == "L":
                links[parts[2]] = parts[1]

        encoded_rules, indices = {}, {}
        for zone_id in sorted(canonical):
            rule = rule_for(archive.read(ZONE_PATH + zone_id), zone_id)
            indices[zone_id] = encoded_rules.setdefault(rule, len(encoded_rules) + 1)

    for alias in links:
        seen, target = set(), links[alias]
        while target in links:
            if target in seen:
                raise ValueError(f"Cycle in IANA links for {alias}")
            seen.add(target)
            target = links[target]
        if target not in canonical:
            raise ValueError(f"Missing IANA zone {target} for {alias}")
        links[alias] = target

    # Store canonical IDs only once. Alias targets refer to their 1-based row.
    positions = {zone_id: row for row, zone_id in enumerate(indices, 1)}
    ids = "\n".join(f"{zone_id} {index}" for zone_id, index in indices.items())
    aliases = "\n".join(f"{alias} {positions[target]}" for alias, target in sorted(links.items()))
    dictionary, rules = pack_rules(encoded_rules)
    if any("]===]" in field for field in (ids, aliases, dictionary, rules)):
        raise ValueError("Time zone encoding contains a Lua literal delimiter")

    return "\n".join([
        "-- Generated by tools/BFL-GenerateTimeZones.py from the public-domain IANA Time Zone Database.",
        f"-- IANA {version}. UTC instants from 2000-01-01 up to but excluding 2051-01-01.",
        "local _, namespace = ...",
        'rawset(namespace, "timeZoneData", {',
        f'\tversion = "{version}",',
        f"\tfirst = {START},",
        f"\tlast = {STOP},",
        f"\tpackedIDs = [===[{ids}]===],",
        f"\tpackedLinks = [===[{aliases}]===],",
        f"\tdictionary = [===[{dictionary}]===],",
        f"\tpackedRules = [===[{rules}]===],",
        "})",
        "",
    ])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wheel", type=Path)
    args = parser.parse_args()
    output = generate(args.wheel)
    OUTPUT.write_text(output, encoding="utf-8", newline="\n")
    print(f"{OUTPUT}: {len(output)} bytes")


if __name__ == "__main__":
    main()
