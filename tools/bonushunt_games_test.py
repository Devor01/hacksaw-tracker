"""Test: are the per-game Stake spins that collectors/bonushunt_games.ps1 saves complete and correct?

Run every 30 minutes by .github/workflows/bonushunt-fill-test.yml (same window, until 21 Dec 2026), next to the
fill-in test. Each run reads Hacksaw's whole game list for the last 24 hours, 7 days and 30 days, the same way the
collector does, and checks it against the studio total Bonushunt gives for the same window:
- complete: as many different games came back as Bonushunt says there are (no game missing or counted twice);
- adds up: the games' spins add up to the studio's spins;
- how the 24-hour figure moves through the day, to see how much the hour of the daily reading matters.
Results go to games.csv and games-summary.md on the bonushunt-fill-test branch.

Usage: python3 bonushunt_games_test.py <results folder>
"""
import csv
import json
import os
import sys
import urllib.request
from datetime import datetime, timezone

B = "https://bonushunt.gg/api/public/provider-analytics"
H = {"User-Agent": "hacksaw-tracker games test"}
TRACK = ["Wanted Dead or a Wild", "Lead for Lunch", "Le Gift Grabber", "Dork Show"]
out = sys.argv[1]
path = os.path.join(out, "games.csv")
now = datetime.now(timezone.utc)


def get(u):
    with urllib.request.urlopen(urllib.request.Request(u, headers=H), timeout=60) as r:
        return json.load(r)


def read(win):
    """All pages sorted by spins, like the collector: first copy of each game, re-read up to 2 times if short."""
    seen, total, tries, dups = {}, None, 0, 0
    while tries < 3:
        tries += 1
        off = 0
        while True:
            r = get(f"{B}/games?provider=Hacksaw%20Gaming&window={win}&sort=bets&desc=1&offset={off}&limit=100")
            total = r.get("total", total)
            items = next(v for v in r.values() if isinstance(v, list))
            for g in items:
                if g["slug"] in seen and tries == 1:
                    dups += 1
                seen.setdefault(g["slug"], g)
            off += 100
            if len(items) < 100:
                break
        if total is None or len(seen) >= total:
            break
    return seen, total, tries, dups


ov = get(B)
new = not os.path.exists(path)
with open(path, "a", newline="") as f:
    w = csv.writer(f)
    if new:
        w.writerow(["read_at", "overview_fetched_at", "window", "games_said", "games_got", "tries", "repeats_first_pass",
                    "games_sum", "studio_total", "diff"] + TRACK)
    for win in ["day", "week", "month"]:
        games, total, tries, dups = read(win)
        st = next((p for p in ov["windowsEngine"][win]["rows"] if p.get("provider") == "Hacksaw Gaming"), {})
        s, t = sum(g["bets"] for g in games.values()), st.get("bets")
        byname = {g["name"]: g["bets"] for g in games.values()}
        w.writerow([now.strftime("%Y-%m-%dT%H:%M:%SZ"), ov.get("fetchedAt", ""), win, total, len(games), tries, dups,
                    s, t, "" if t is None else s - t] + [byname.get(n, "") for n in TRACK])

rows = list(csv.DictReader(open(path)))
lines = ["# Bonushunt per-game test", "", f"Updated {now:%Y-%m-%d %H:%M} UTC. {len(rows) // 3} readings.", ""]
for win in ["day", "week", "month"]:
    rs = [r for r in rows if r["window"] == win]
    full = sum(1 for r in rs if r["games_got"] == r["games_said"])
    diffs = [abs(int(r["diff"])) / max(1, int(r["studio_total"])) for r in rs if r["diff"] != ""]
    lines.append(f"- **{win}**: complete in {full} of {len(rs)} readings; re-read needed {sum(1 for r in rs if r['tries'] != '1')} times; "
                 f"games vs studio total: largest gap {max(diffs) * 100 if diffs else 0:.4f}%, exact in {sum(1 for d in diffs if d == 0)}.")
lines += ["", "24-hour spins through the day (each reading):", "",
          "| Read at (UTC) | All Hacksaw games | " + " | ".join(TRACK) + " |", "|---|---|" + "---|" * len(TRACK)]
for r in [r for r in rows if r["window"] == "day"][-60:]:
    lines.append(f"| {r['read_at'][:16].replace('T', ' ')} | {int(r['games_sum']):,} | " +
                 " | ".join(f"{int(r[n]):,}" if r[n] else "–" for n in TRACK) + " |")
open(os.path.join(out, "games-summary.md"), "w").write("\n".join(lines) + "\n")
