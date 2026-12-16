"""Test: how long after a UTC day ends does Bonushunt hold that day's final figures?

Run every 30 minutes by .github/workflows/bonushunt-fill-test.yml until 21 Dec 2026. Each run makes one request to
the same open endpoint the collector uses and appends what it holds for the newest days to fill.csv, with the time of
the reading. It then rewrites summary.md: for every day that has been over for at least 40 hours, the latest reading
counts as final, and the table shows how much of the final figure each earlier reading held, and from which hour on
every reading matched the final figure exactly.

Usage: python3 bonushunt_fill_test.py <results folder>
"""
import csv
import json
import os
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

STUDIOS = ["Hacksaw Gaming", "Pragmatic Play", "Nolimit City", "Stake Engine"]
METRICS = ["bets", "wagered", "ggr"]
DAYS_KEPT = 4          # newest days recorded per reading
FINAL_AFTER = 40       # hours after a day's end from which its latest reading counts as final
CHECK_HOURS = [1, 2, 3, 4, 6, 8, 10, 12, 15, 18, 24, 30, 36]

out = sys.argv[1]
fill = os.path.join(out, "fill.csv")
now = datetime.now(timezone.utc)

query = "&".join("studio=" + urllib.parse.quote(s) for s in STUDIOS)
req = urllib.request.Request(
    "https://bonushunt.gg/api/public/provider-analytics/compare?engine=1&" + query,
    headers={"User-Agent": "hacksaw-tracker fill test"},
)
with urllib.request.urlopen(req, timeout=60) as r:
    res = json.load(r)

days = [str(d)[:10] for d in res["days"]]
sets = [("All slots", res["totals"])] + [(s["provider"], s) for s in res["series"]]

new = not os.path.exists(fill)
with open(fill, "a", newline="") as f:
    w = csv.writer(f)
    if new:
        w.writerow(["read_at", "day", "hours_after_end", "series", "bets", "wagered", "ggr"])
    for i in range(max(0, len(days) - DAYS_KEPT), len(days)):
        end = datetime.fromisoformat(days[i]).replace(tzinfo=timezone.utc) + timedelta(days=1)
        hours = round((now - end).total_seconds() / 3600, 2)
        for name, s in sets:
            vals = [s[m][i] for m in METRICS]
            w.writerow([now.strftime("%Y-%m-%dT%H:%M:%SZ"), days[i], hours, name] + ["" if v is None else v for v in vals])

# Summary
rows = list(csv.DictReader(open(fill)))
by = {}
for r in rows:
    by.setdefault((r["day"], r["series"]), []).append(r)

lines = [
    "# Bonushunt fill-in test",
    "",
    f"Updated {now:%Y-%m-%d %H:%M} UTC. {len(rows)} rows. A day ends at 00:00 UTC the next day.",
    "",
    "Percent of the final figure held at each point after the day's end (the latest reading before that hour).",
    "'Exact from' is the hour from which every reading equalled the final figure in spins, amount wagered and casino",
    "win. Days count once they have been over for at least 40 hours, if the first reading came within 24 hours of the end.",
    "",
]
header = "| Day | Series | " + " | ".join(f"{h} h" for h in CHECK_HOURS) + " | Exact from |"
lines += [header, "|" + "---|" * (len(CHECK_HOURS) + 3)]
for (day, name), rs in sorted(by.items()):
    rs = sorted(rs, key=lambda r: float(r["hours_after_end"]))
    if float(rs[-1]["hours_after_end"]) < FINAL_AFTER or float(rs[0]["hours_after_end"]) > 24 \
            or name not in ("All slots", "Hacksaw Gaming"):
        continue
    final = rs[-1]
    fb = float(final["bets"] or 0)
    cells = []
    for h in CHECK_HOURS:
        before = [r for r in rs if float(r["hours_after_end"]) <= h]
        if not before or float(before[0]["hours_after_end"]) > h:
            cells.append("–")
        else:
            b = float(before[-1]["bets"] or 0)
            cells.append(f"{100 * b / fb:.2f}%" if fb else "–")
    exact = None
    for r in reversed(rs):
        if all(r[m] == final[m] for m in METRICS):
            exact = r["hours_after_end"]
        else:
            break
    first = float(rs[0]["hours_after_end"])
    note = f"{float(exact):.1f} h" if exact is not None else "–"
    if exact is not None and float(exact) == first and first > 0.5:
        note += " (already at first reading)"
    lines.append(f"| {day} | {name} | " + " | ".join(cells) + f" | {note} |")

open(os.path.join(out, "summary.md"), "w").write("\n".join(lines) + "\n")
print(f"read {len(days)} days, newest {days[-1]}")
