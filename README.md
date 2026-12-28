# Hacksaw tracker

How much Hacksaw Gaming's slots are played, compared with slots from other studios. The numbers are collected
automatically and shown on one page, `docs/index.html`, published with GitHub Pages.

## Where the numbers come from

| Source | What it gives | How it is read |
|---|---|---|
| Stake, through [bonushunt.gg](https://bonushunt.gg/provider-analytics) | Spins, amount bet and casino win per day for every studio at Stake, since October 1, 2026. Spins on each Hacksaw game in the last 24 hours, since December 18, 2026 | Once a day, from Bonushunt's public API. Bonushunt gets the numbers from Stake |
| [Spindex](https://spindex.net) | Spins per studio and per Hacksaw game at 17 crypto casinos | Once a day, from its open web pages |
| Kick and Twitch | How many people are watching slot streams | Every three hours, from their APIs |
| Hacksaw's quarterly reports | Revenue, growth in spins, and how much comes from the biggest games | Typed in after each report |
| CoinGecko | The Bitcoin price | Once a day, from its API |
| Tranco | How popular the websites of six crypto casinos are (saved, not shown) | Once a day |
| News | Events that can move the numbers, such as a new law or a casino promotion | Typed in, with a link |

## Read this before using the Spindex numbers

**Spindex only records a small part of all spins.** It picks up bets from the live bet lists that crypto casinos show
publicly. From November 24 to December 23, 2026 it recorded 42.5 million spins at all 17 casinos together. Stake alone
counted 3,123 million in the same days.

So the Spindex numbers show whether play goes up or down. They don't show how many spins there really are.

- Spindex gets almost nothing from Stake: about 1 in 1,000 of the spins there. It mostly shows the other 16 casinos.
- Stake Engine, Stake's own platform for small studios, is played almost only at Stake. So it looks much too small on
  Spindex. The Stake numbers show its real size.
- If every studio drops on the same day, Spindex probably missed part of that day.
- Licensed casinos are not included.

The Stake numbers are Stake's own count of every spin. They are real amounts, but for one casino only.

## How spins per day are worked out

- **Spindex** only shows totals for the last 30 days. Spins on a single day are the new total, minus the total from the
  day before, plus the spins of the day that dropped out of the 30 days. The first 30 days (November 21 to December 20,
  2026) come from the daily charts on Spindex's game pages. If a day is not read, the next reading covers both days, and
  the spins are split evenly between them.
- **Stake, per studio:** real calendar days in UTC. Bonushunt needs a few hours to fill in a day, so a day is saved 8
  hours after it ends.
- **Stake, per game:** there are only totals for the last 24 hours, 7 days and 30 days. The 24-hour number is read once a
  day around 07:30 UTC and shown on the day before. Days before the first reading are an estimate from the 7-day and
  30-day totals. They are drawn as dotted lines and not saved.

## The data

Everything saved is in `data/`. Apart from the list of events, every row is one number: `time,source,metric,series,value`.

- Saved rows are never deleted or rounded. `tools/check-data.sh` compares every data file with the last commit, and
  nothing is saved if a row is missing. A number only changes when the same day is read again.
- `data/manual/` has the reports, the events and the Spindex readings. The text of every Spindex reading is kept in
  `data/manual/spindex-raw/`.
- `data/archive/` has older, rounded Spindex readings that exact ones have replaced.
- Twitch readings from before December 14, 2026 counted the wrong category. They are saved but not shown.

## The code

`collectors/*.ps1` → `data/*.csv` → `build.ps1` → `docs/data.js` → `docs/index.html`

- `.github/workflows/collect.yml` runs `run.ps1` every three hours. That starts every collector, and then `build.ps1`.
- `config.json` has the settings: which studios belong to Hacksaw's OpenRGS platform or to Stake Engine, which casinos
  Spindex follows, and when the next reports come.
- `agent/spindex-daily.md` has the steps of the daily Spindex reading. `tools/spindex_read.py` turns it into data.
- `collectors/which_casinos.ps1` is a one-time test: can the computers that run this read casinos' own pages? The scripts in
  `tools/casinos/` look for Hacksaw's games at twelve casinos. The results are in `data/casinos/checks.csv`, and the page
  doesn't use them.
- To see the page on your own computer: `python3 -m http.server 8080 --directory docs`, then open http://localhost:8080.
