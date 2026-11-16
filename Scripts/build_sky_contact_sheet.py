#!/usr/bin/env python3
"""Build a labeled contact sheet and portable archive from simulator captures."""
from __future__ import annotations

import argparse
import json
import zipfile
from collections import OrderedDict
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

WEATHER_ORDER = ("clear", "partlyCloudy", "cloudy", "fog", "rain", "snow", "thunderstorm")
WEATHER_LABELS = {
    "clear": "CLEAR",
    "partlyCloudy": "PARTLY CLOUDY",
    "cloudy": "CLOUDY",
    "fog": "FOG",
    "rain": "RAIN",
    "snow": "SNOW",
    "thunderstorm": "THUNDERSTORM",
}
SEASON_ORDER = ("spring", "summer", "autumn", "winter")
TIME_ORDER = ("night", "dawn", "morning", "noon", "sunset", "twilight")


def load_font(size: int) -> ImageFont.ImageFont:
    candidates = (
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/Library/Fonts/Arial.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation2/LiberationSans-Regular.ttf",
    )
    for candidate in candidates:
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, size=size)
    return ImageFont.load_default()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=Path, required=True, help="Folder containing screenshot JPGs and manifest.json")
    parser.add_argument("--archive", type=Path, required=True, help="Output zip path")
    args = parser.parse_args()

    manifest_path = args.input / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    captures = manifest.get("captures", [])
    if len(captures) != 84:
        raise SystemExit(f"Expected 84 simulator captures in {manifest_path}, found {len(captures)}")

    grouped: OrderedDict[tuple[str, str], dict[str, dict[str, str]]] = OrderedDict()
    for capture in captures:
        key = (capture["season"], capture["time"])
        grouped.setdefault(key, {})[capture["weather"]] = capture
    rows = [
        (season, time_name, grouped[(season, time_name)])
        for season in SEASON_ORDER
        for time_name in TIME_ORDER
        if (season, time_name) in grouped
    ]
    if len(rows) != 12 or any(set(items) != set(WEATHER_ORDER) for _, _, items in rows):
        raise SystemExit("The preview matrix is incomplete: each season/time row must contain all seven weather states")

    margin = 20
    image_width, image_height = 104, 225
    column_gap = 8
    row_header_height = 23
    caption_height = 19
    row_gap = 9
    column_width = image_width
    sheet_width = margin * 2 + len(WEATHER_ORDER) * column_width + (len(WEATHER_ORDER) - 1) * column_gap
    header_height = 120
    row_height = row_header_height + image_height + caption_height + row_gap
    sheet_height = header_height + len(rows) * row_height + margin

    background = (19, 23, 31)
    sheet = Image.new("RGB", (sheet_width, sheet_height), background)
    draw = ImageDraw.Draw(sheet)
    title_font = load_font(24)
    subhead_font = load_font(13)
    header_font = load_font(9)
    row_font = load_font(13)
    caption_font = load_font(9)

    draw.text((margin, 18), "ZAKHO PRAYER · SKY TEST MATRIX", font=title_font, fill=(246, 248, 252))
    draw.text(
        (margin, 54),
        "84 ACTUAL IPHONE 13 PRO MAX SIMULATOR CAPTURES · TEST CONDITIONS ONLY · NOT LIVE WEATHER",
        font=subhead_font,
        fill=(179, 190, 205),
    )
    draw.text((margin, 79), "Original BridgeDay · BridgeDawn · BridgeNight · BridgeRain backgrounds", font=subhead_font, fill=(133, 173, 207))

    columns_y = header_height - 17
    for col, weather in enumerate(WEATHER_ORDER):
        x = margin + col * (column_width + column_gap)
        draw.text((x, columns_y), WEATHER_LABELS[weather], font=header_font, fill=(219, 226, 236))

    resampling = getattr(Image, "Resampling", Image).LANCZOS
    for row, (season, time_name, items) in enumerate(rows):
        top = header_height + row * row_height
        draw.text((margin, top), f"{season.upper()}  ·  {time_name.upper()}", font=row_font, fill=(235, 195, 116))
        top += row_header_height
        for col, weather in enumerate(WEATHER_ORDER):
            capture = items[weather]
            image_path = args.input / capture["file"]
            if not image_path.is_file():
                raise SystemExit(f"Missing simulator screenshot: {image_path}")
            with Image.open(image_path) as source:
                thumb = ImageOps.fit(source.convert("RGB"), (image_width, image_height), method=resampling)
            x = margin + col * (column_width + column_gap)
            sheet.paste(thumb, (x, top))
            draw.rectangle((x, top, x + image_width - 1, top + image_height - 1), outline=(104, 119, 139), width=1)
            label = WEATHER_LABELS[weather]
            text_box = draw.textbbox((0, 0), label, font=caption_font)
            text_width = text_box[2] - text_box[0]
            draw.text((x + (image_width - text_width) / 2, top + image_height + 3), label, font=caption_font, fill=(214, 221, 231))

    sheet_path = args.input / "contact-sheet.jpg"
    sheet.save(sheet_path, "JPEG", quality=91, optimize=True)

    args.archive.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(args.archive, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        archive.write(manifest_path, "manifest.json")
        archive.write(sheet_path, "contact-sheet.jpg")
        for capture in captures:
            image_path = args.input / capture["file"]
            archive.write(image_path, capture["file"])
    print(f"Contact sheet: {sheet_path} ({sheet.width}x{sheet.height})")
    print(f"Preview archive: {args.archive} ({args.archive.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
