"""Return one compact Open-Meteo observation for an explicitly configured city."""
import json
import math
import sys
from http.client import HTTPException
from urllib.parse import urlencode
from urllib.request import Request, urlopen

SEARCH = "https://geocoding-api.open-meteo.com/v1/search"
FORECAST = "https://api.open-meteo.com/v1/forecast"


def fetch(endpoint, **params):
    request = Request(endpoint + "?" + urlencode(params), headers={"User-Agent": "RevelationShell/1.0"})
    with urlopen(request, timeout=7) as response:
        return json.loads(response.read(65536))


def observation(city, language):
    city = city.strip()
    if not 2 <= len(city) <= 80 or not city.isprintable():
        return {"error": "city"}
    places = fetch(SEARCH, name=city, language="en" if language == "en" else "ru", count=1)
    if not isinstance(places, dict):
        raise ValueError("invalid city response")
    if not places.get("results"):
        return {"error": "city"}
    place = places["results"][0]
    lat, lon = float(place["latitude"]), float(place["longitude"])
    if not (-90 <= lat <= 90 and -180 <= lon <= 180):
        raise ValueError("invalid coordinates")
    point = fetch(FORECAST, latitude=lat, longitude=lon,
                  current="temperature_2m,weather_code,is_day", forecast_days=1)["current"]
    temperature = float(point["temperature_2m"])
    code = int(point["weather_code"])
    if not math.isfinite(temperature) or not 0 <= code <= 99:
        raise ValueError("invalid observation")
    return {"place": str(place["name"])[:64], "temperature": round(temperature),
            "code": code, "day": point["is_day"] == 1}


if __name__ == "__main__":
    try:
        result = observation(*sys.argv[1:])
    except (KeyError, IndexError, OSError, ValueError, TypeError, OverflowError, HTTPException):
        result = {"error": "network"}
    print(json.dumps(result, allow_nan=False))
