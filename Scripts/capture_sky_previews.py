#!/usr/bin/env python3
"""Capture deterministic sky states from the iPhone 13 Pro Max simulator."""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import time
from pathlib import Path

from PIL import Image

BUNDLE_ID = "com.waleedzaxoy.zakhoprayer.new"
SEASONS = ("spring", "summer", "autumn", "winter")
TIMES = ("night", "dawn", "morning", "noon", "sunset", "twilight")
WEATHER = ("clear", "partlyCloudy", "cloudy", "fog", "rain", "snow", "thunderstorm")
TEST_CONDITION = "SIMULATOR TEST ONLY · NOT LIVE WEATHER"


def run(*args: str) -> None:
    subprocess.run(["xcrun", "simctl", *args], check=True)


def matrix() -> list[tuple[str, str, str]]:
    # Summer covers every daily transition; each other season covers both daytime and night.
    return [
        (season, time_name, weather)
        for season in SEASONS
        for time_name in TIMES
        for weather in WEATHER
        if season == "summer" or time_name in {"noon", "night"}
    ]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default="build/sky-previews", type=Path)
    parser.add_argument("--wait-seconds", default=2.0, type=float)
    args = parser.parse_args()

    device = os.environ.get("DEVICE_13_ID")
    if not device:
        raise SystemExit("DEVICE_13_ID must identify the iPhone 13 Pro Max simulator")

    captures = matrix()
    if len(captures) != 84:
        raise AssertionError(f"Expected 84 captures, got {len(captures)}")

    args.output.mkdir(parents=True, exist_ok=True)
    manifest = {
        "bundle_id": BUNDLE_ID,
        "device_id": device,
        "device_model": "iPhone 13 Pro Max",
        "condition": TEST_CONDITION,
        "weather_source": "simulated test inputs; not live weather",
        "captures": [],
    }

    for index, (season, time_name, weather) in enumerate(captures, start=1):
        stem = f"{index:03d}-{season}-{time_name}-{weather}"
        subprocess.run(["xcrun", "simctl", "terminate", device, BUNDLE_ID], check=False)
        run(
            "launch", device, BUNDLE_ID,
            "-sky-preview-season", season,
            "-sky-preview-time", time_name,
            "-sky-preview-weather", weather,
            "-sky-preview-immersive", "YES",
        )
        time.sleep(min(max(args.wait_seconds, 0.0), 2.0))

        screenshot = args.output / f"{stem}.jpg"
        raw_screenshot = args.output / f".{stem}.capture.png"
        run("io", device, "screenshot", str(raw_screenshot))
        with Image.open(raw_screenshot) as captured:
            captured.convert("RGB").save(screenshot, "JPEG", quality=91, optimize=True)
        raw_screenshot.unlink(missing_ok=True)
        run("terminate", device, BUNDLE_ID)

        manifest["captures"].append({
            "file": screenshot.name,
            "season": season,
            "time": time_name,
            "weather": weather,
            "condition": TEST_CONDITION,
        })
        print(f"[{index:02d}/{len(captures)}] {screenshot}", flush=True)

    (args.output / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main()
