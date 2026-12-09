"""Fills each demo entry's missing "weather" and "dayPhase" from Open-Meteo, as the app would have at that moment.
Same WMO mapping and sun bands as the app (OpenMeteoWeatherClient, DayPhase). Usage: python3 -I Demo/fill-weather.py"""
import json, os, sys, urllib.parse, urllib.request
from datetime import datetime, timedelta, timezone

path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "journal.json")
journal = json.load(open(path))

def condition(code, wind):
    if code <= 3 and wind >= 40: return "windy"
    if code in (0, 1): return "clear"
    if code in (2, 3): return "cloudy"
    if code in (45, 48): return "foggy"
    if 51 <= code <= 67 or 80 <= code <= 82: return "rainy"
    if 71 <= code <= 77 or code in (85, 86): return "snowy"
    if 95 <= code <= 99: return "stormy"
    return None

def day_phase(at, sunrise, sunset):
    m = timedelta(minutes=1)
    if sunrise - 40 * m <= at < sunrise + 20 * m: return "dawn"
    if sunrise + 20 * m <= at < sunset - 60 * m: return "day"
    if sunset - 60 * m <= at < sunset: return "goldenHour"
    if sunset <= at < sunset + 40 * m: return "dusk"
    return "night"

def reading(lat, lon, at):
    day = at.astimezone(timezone.utc).date()
    old = datetime.now(timezone.utc).date() - day > timedelta(days=80)
    host = "archive-api.open-meteo.com/v1/archive" if old else "api.open-meteo.com/v1/forecast"
    query = urllib.parse.urlencode({
        "latitude": lat, "longitude": lon, "start_date": str(day - timedelta(days=1)), "end_date": str(day + timedelta(days=1)),
        "hourly": "weather_code,wind_speed_10m", "daily": "sunrise,sunset", "timezone": "UTC", "timeformat": "unixtime",
    })
    data = json.load(urllib.request.urlopen(f"https://{host}?{query}", timeout=30))
    hours = data["hourly"]["time"]
    i = min(range(len(hours)), key=lambda k: abs(hours[k] - at.timestamp()))
    weather = condition(data["hourly"]["weather_code"][i], data["hourly"]["wind_speed_10m"][i])
    suns = list(zip(data["daily"]["sunrise"], data["daily"]["sunset"]))
    sunrise, sunset = min(suns, key=lambda s: abs((s[0] + s[1]) / 2 - at.timestamp()))
    phase = day_phase(at, datetime.fromtimestamp(sunrise, timezone.utc), datetime.fromtimestamp(sunset, timezone.utc))
    return weather, phase

for trip in journal["trips"]:
    for entry in trip["entries"]:
        if "latitude" not in entry or ("weather" in entry and "dayPhase" in entry): continue
        weather, phase = reading(entry["latitude"], entry["longitude"], datetime.fromisoformat(entry["at"]))
        if weather: entry.setdefault("weather", weather)
        entry.setdefault("dayPhase", phase)
        print(trip["name"], entry["at"], weather, phase, file=sys.stderr)

json.dump(journal, open(path, "w"), indent=2, ensure_ascii=False)
open(path, "a").write("\n")
