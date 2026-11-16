#!/usr/bin/env python3
"""Validate the monthly AlAdhan calendar used to schedule local prayer reminders."""

from __future__ import annotations

import json
import re
import urllib.parse
import urllib.request
from datetime import datetime
from zoneinfo import ZoneInfo

LATITUDE = 37.1445
LONGITUDE = 42.6856
METHOD = 3
SCHOOL = 0
TIMEZONE = ZoneInfo("Asia/Baghdad")
PRAYER_NAMES = ("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")


def main() -> None:
    now = datetime.now(TIMEZONE)
    query = urllib.parse.urlencode(
        {
            "latitude": f"{LATITUDE:.4f}",
            "longitude": f"{LONGITUDE:.4f}",
            "method": str(METHOD),
            "school": str(SCHOOL),
        }
    )
    url = f"https://api.aladhan.com/v1/calendar/{now.year}/{now.month}?{query}"
    request = urllib.request.Request(url, headers={"User-Agent": "ZakhoPrayer-CI/1.0"})
    with urllib.request.urlopen(request, timeout=25) as response:
        payload = json.load(response)

    if payload.get("code") != 200:
        raise SystemExit(f"AlAdhan calendar returned API code {payload.get('code')!r}.")

    data = payload.get("data")
    if not isinstance(data, list) or not data:
        raise SystemExit("AlAdhan calendar response contains no days.")

    today_text = now.strftime("%d-%m-%Y")
    today = next(
        (
            entry
            for entry in data
            if entry.get("date", {}).get("gregorian", {}).get("date") == today_text
        ),
        None,
    )
    if today is None:
        raise SystemExit(f"AlAdhan calendar does not include today's Zakho entry ({today_text}).")

    meta = today.get("meta", {})
    if meta.get("timezone") != "Asia/Baghdad":
        raise SystemExit(f"Unexpected AlAdhan timezone: {meta.get('timezone')!r}.")
    if meta.get("method", {}).get("id") != METHOD:
        raise SystemExit(f"Unexpected AlAdhan calculation method: {meta.get('method')!r}.")

    timings = today.get("timings", {})
    missing = [name for name in PRAYER_NAMES if name not in timings]
    if missing:
        raise SystemExit(f"AlAdhan calendar is missing prayer fields: {missing}.")
    for name in PRAYER_NAMES:
        value = str(timings[name])[:5]
        if not re.fullmatch(r"(?:[01]\d|2[0-3]):[0-5]\d", value):
            raise SystemExit(f"Invalid {name} time from AlAdhan: {timings[name]!r}.")

    print(
        json.dumps(
            {
                "provider": "AlAdhan",
                "calendar_days": len(data),
                "date": today_text,
                "coordinates": [LATITUDE, LONGITUDE],
                "timezone": meta["timezone"],
                "method_id": meta["method"]["id"],
                "school": SCHOOL,
                "prayer_times": {name: str(timings[name])[:5] for name in PRAYER_NAMES},
                "reminder_horizon_days": 12,
                "maximum_prayer_notifications": 60,
            },
            indent=2,
        )
    )
    print("AlAdhan monthly calendar location, timezone, method, and prayer times verified.")


if __name__ == "__main__":
    main()
