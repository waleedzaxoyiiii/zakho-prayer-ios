#!/usr/bin/env python3
"""Smoke-check Open-Meteo's live Zakho response without inventing fallbacks."""

from datetime import datetime, timezone
from math import asin, cos, isfinite, radians, sin, sqrt
from time import sleep
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen
from zoneinfo import ZoneInfo
import json
import sys

LATITUDE = 37.14871
LONGITUDE = 42.68591
TIME_ZONE = ZoneInfo("Asia/Baghdad")
CURRENT_FIELDS = (
    "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,"
    "wind_speed_10m,wind_direction_10m,precipitation,cloud_cover"
)
PARAMETERS = {
    "latitude": LATITUDE,
    "longitude": LONGITUDE,
    "current": CURRENT_FIELDS,
    "hourly": "temperature_2m,weather_code,precipitation_probability",
    "daily": "temperature_2m_max,temperature_2m_min",
    "forecast_days": 2,
    "temperature_unit": "celsius",
    "wind_speed_unit": "kmh",
    "precipitation_unit": "mm",
    "timezone": "Asia/Baghdad",
}


def distance_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    earth_radius_km = 6371.0
    d_lat = radians(lat2 - lat1)
    d_lon = radians(lon2 - lon1)
    a = sin(d_lat / 2) ** 2 + cos(radians(lat1)) * cos(radians(lat2)) * sin(d_lon / 2) ** 2
    return 2 * earth_radius_km * asin(sqrt(a))


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(f"Weather API check failed: {message}")


def fetch_payload(request: Request, attempts: int = 3) -> dict:
    for attempt in range(1, attempts + 1):
        try:
            with urlopen(request, timeout=25) as response:
                require(response.status == 200, f"unexpected HTTP status {response.status}")
                return json.load(response)
        except HTTPError as error:
            if error.code < 500 or attempt == attempts:
                raise SystemExit(f"Weather API check failed: HTTP {error.code} after {attempt} attempt(s)") from error
        except (URLError, OSError) as error:
            if attempt == attempts:
                raise SystemExit(f"Weather API check failed after {attempts} attempts: {error}") from error

        delay_seconds = min(2 ** attempt, 8)
        print(
            f"Open-Meteo connection attempt {attempt}/{attempts} failed; retrying in {delay_seconds}s.",
            file=sys.stderr,
        )
        sleep(delay_seconds)

    raise SystemExit("Weather API check failed without a response.")


url = "https://api.open-meteo.com/v1/forecast?" + urlencode(PARAMETERS)
request = Request(url, headers={"User-Agent": "ZakhoPrayer-Weather-Verification/1.0"})
payload = fetch_payload(request)

require(payload.get("timezone") == "Asia/Baghdad", "timezone is not Asia/Baghdad")
resolved_lat = float(payload["latitude"])
resolved_lon = float(payload["longitude"])
grid_distance = distance_km(LATITUDE, LONGITUDE, resolved_lat, resolved_lon)
require(grid_distance <= 15.0, f"returned model grid is {grid_distance:.1f} km from the exact requested Zakho coordinates")

current = payload["current"]
units = payload["current_units"]
required_units = {
    "temperature_2m": "°C",
    "apparent_temperature": "°C",
    "relative_humidity_2m": "%",
    "wind_speed_10m": "km/h",
    "wind_direction_10m": "°",
    "precipitation": "mm",
    "cloud_cover": "%",
}
for field, unit in required_units.items():
    require(units.get(field) == unit, f"{field} unit is {units.get(field)!r}, expected {unit!r}")
    value = current.get(field)
    require(isinstance(value, (int, float)) and isfinite(float(value)), f"missing or non-numeric current field {field}")

require(0 <= int(current["relative_humidity_2m"]) <= 100, "relative humidity is out of range")
require(0 <= int(current["cloud_cover"]) <= 100, "cloud cover is out of range")
require(0 <= int(current["weather_code"]) <= 99, "weather code is out of range")
require(int(current["is_day"]) in (0, 1), "is_day must be 0 or 1")
require(0 <= float(current["wind_direction_10m"]) <= 360, "wind direction is out of range")

valid_at = datetime.strptime(current["time"], "%Y-%m-%dT%H:%M").replace(tzinfo=TIME_ZONE)
now = datetime.now(TIME_ZONE)
age_minutes = (now - valid_at).total_seconds() / 60
require(-15 <= age_minutes <= 90, f"current model timestamp is unexpectedly old/future ({age_minutes:.0f} minutes)")

hourly = payload.get("hourly", {})
daily = payload.get("daily", {})
require(len(hourly.get("time", [])) >= 8, "hourly forecast is missing")
require(bool(daily.get("temperature_2m_max")) and bool(daily.get("temperature_2m_min")), "daily high/low is missing")

summary = {
    "provider": "Open-Meteo",
    "model_selection": "provider default; response does not expose a single named model ID",
    "requested_coordinates": f"{LATITUDE:.5f}, {LONGITUDE:.5f}",
    "resolved_grid_center": f"{resolved_lat:.5f}, {resolved_lon:.5f}",
    "grid_distance_km": round(grid_distance, 2),
    "elevation_m": payload.get("elevation"),
    "timezone": payload["timezone"],
    "current_valid_local_time": current["time"],
    "current_data_age_minutes": round(age_minutes, 1),
    "air_temperature_c": current["temperature_2m"],
    "apparent_temperature_c": current["apparent_temperature"],
    "weather_code": current["weather_code"],
    "is_day": bool(current["is_day"]),
    "humidity_percent": current["relative_humidity_2m"],
    "wind_speed_kmh": current["wind_speed_10m"],
    "wind_direction_degrees": current["wind_direction_10m"],
    "precipitation_mm": current["precipitation"],
    "cloud_cover_percent": current["cloud_cover"],
    "units": required_units,
    "hourly_points": len(hourly["time"]),
}
print(json.dumps(summary, indent=2))
print("Open-Meteo live location, response grid, timezone, freshness, fields and units verified.")
