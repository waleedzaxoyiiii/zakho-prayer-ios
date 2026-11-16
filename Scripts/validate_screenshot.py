#!/usr/bin/env python3
"""Reject legacy black letterboxing in a real iPhone 13 Pro Max capture."""
import argparse
import json
from pathlib import Path

from PIL import Image


def inspect(path: Path) -> dict:
    image = Image.open(path).convert("RGB")
    width, height = image.size
    if (width, height) != (1284, 2778):
        raise AssertionError(f"Expected iPhone 13 Pro Max 1284x2778, got {width}x{height}")
    # Ignore the outermost 3% and inspect a central horizontal strip. The notch
    # and status icons do not create full-width black rows; compatibility bars do.
    left, right = int(width * 0.20), int(width * 0.80)
    run = longest_run = 0
    longest_end = 0
    for y in range(int(height * 0.03), int(height * 0.97)):
        row = [image.getpixel((x, y)) for x in range(left, right, 3)]
        black_fraction = sum(max(pixel) <= 3 for pixel in row) / len(row)
        run = run + 1 if black_fraction >= 0.995 else 0
        if run > longest_run:
            longest_run, longest_end = run, y
    result = {
        "path": str(path),
        "width": width,
        "height": height,
        "longest_black_band_pixels": longest_run,
        "longest_band_end_y": longest_end,
        "passed": longest_run < 72,
    }
    print(json.dumps(result, indent=2))
    if not result["passed"]:
        raise AssertionError(f"Found a {longest_run}px solid-black horizontal band")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("screenshot", type=Path)
    inspect(parser.parse_args().screenshot)
