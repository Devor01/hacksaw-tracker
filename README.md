# Hacksaw tracker

A rough, free signal for two questions about Hacksaw AB:

1. **Market share:** are Hacksaw's slots holding, gaining or losing share of play?
2. **Market growth:** is slot gambling growing, and is it moving between crypto sites and licensed ones?

Almost everything runs on GitHub's servers every 3 hours, with your computers off and no Claude usage involved. The one exception is the Spindex reading. It runs once a day in the Claude app on whichever of your computers is on (see "Daily: the Spindex reading").

## What it tracks

| Source | What | How | Needs |
|---|---|---|---|
| Spindex | Slot plays per day on 17 crypto casinos (`spindexCasinos` in `config.json`), as numbers and as shares, with Hacksaw's own games and its OpenRGS studios kept apart; plays per day of each Hacksaw game | Daily, by a scheduled task in the Claude app (see below) | The Claude app open on one of your computers |
| Bonushunt | Money bet on Stake's slots and what the house kept, per day, for all slots, Hacksaw, Pragmatic, Nolimit and the Stake Engine studios together. From Stake's own game statistics, with history back to 1 Oct 2026 | Automatic, once a day ([bonushunt.gg](https://bonushunt.gg/provider-analytics) public API; its terms allow personal tracking) | Nothing |
| Kick API | Slots & Casino viewers, by stream language, and as a share of all Kick viewing | Automatic | Kick developer keys |
| Twitch API | Slots + Virtual Casino viewers (Twitch allows only licensed gambling sites), read by Twitch's fixed category ids. Readings from before 14 Dec 2026 picked up the wrong "Slots" category: they stay in `data/twitch.csv` but the dashboard leaves them out (`twitch.showFrom` in `config.json`) | Automatic | Twitch developer keys (optional) |
| Tranco | Web popularity rank of crypto casino sites | Automatic | Nothing |
| CoinGecko | Bitcoin price, as a control | Automatic | Nothing |
| Hacksaw reports | Quarterly revenue; and, to check Spindex against, the GGR split by game, the top 10 games' share and the growth in rounds played | Manual: `data/manual/quarterly.csv` | Nothing |
| Events | Regulation changes, company news, casino promotions; drawn as numbered dashed lines on every chart | Manual: `data/manual/events.csv` | Nothing |

Spindex agreed to automated collection in December 2026. Its site blocks scripts, though, so GitHub's servers can't read it. Instead, a daily task in the Claude app reads it; see below. If Spindex ever provides a key or a data file that scripts can reach, GitHub can take this over too.

**What Spindex's numbers are.** Spindex records bets from the public bet feeds of 17 crypto casinos (counted on its page of Hacksaw's most played game on 22 December 2026; [its method page](https://spindex.net/methodology) still names 9). It records very little of the play at Stake: about 1 in 900 of the spins Stake itself counts, which is only about 8% of all the plays Spindex records. So Spindex mostly describes the other casinos, and Bonushunt's figures describe Stake. A "play" is one bet, whatever its size, so a 20-cent spin counts the same as a $1,000 one. Licensed casinos aren't covered, so studios that sell mostly to them look small here. Public feeds leave some bets out, and Spindex says coverage shifts when a casino's feed changes, so a sudden jump for every provider at once is more likely a feed change than real play.

**Where the data is kept.** Every run adds its readings to the files in `data/` and commits them, so the full history lives in this repository, not on any PC or in any chat. Saved data is never lost, checked three ways:
- **When a row is saved,** the file is read back. If any row didn't land, the run stops there, and a Spindex reading stays in its paste file to be read again.
- **Before GitHub commits,** `tools/check-data.sh` compares every data file with the last commit. If a file was deleted or got shorter, or a saved row is gone, nothing from that run is saved. Only a value may be updated, when the same day is read again.
- **Superseded data is moved, never deleted.** The rounded Spindex readings of 12–21 December 2026 are in `data/archive/` (see its README), not on the dashboard.
- **Every Spindex reading is also kept as raw text,** exactly as read, in `data/manual/spindex-raw/`. That folder only ever gains files, so a later version of the scripts can always read old readings again.

## One-time setup

1. **GitHub account and repository.** Create a free account at github.com, then a new repository (e.g. `hacksaw-tracker`).
   - *Public* repository: the dashboard gets a free web link (GitHub Pages). Anyone with the link can see it.
   - *Private* repository: GitHub Pages needs a paid plan, but collection still works; open the dashboard locally instead (see "Preview on your PC").
2. **Upload the files.** On the repository page: Add file → Upload files, and drag in everything from this folder. If the hidden `.github` folder doesn't come along, use Add file → Create new file, name it `.github/workflows/collect.yml` and paste in that file's contents.
3. **Turn on the dashboard link (public repos).** Settings → Pages → Source: "Deploy from a branch" → Branch `main`, folder `/docs` → Save. The link shows up on that page after a minute.
4. **Kick keys.** On kick.com: account Settings → Developer → create an app (any name; redirect URL can be `http://localhost`). Copy its Client ID and Client Secret. In the GitHub repository: Settings → Secrets and variables → Actions → New repository secret, once for `KICK_CLIENT_ID` and once for `KICK_CLIENT_SECRET`.
5. **Twitch keys (optional).** At dev.twitch.tv/console/apps: Register your application (category "Analytics Tool", redirect URL `http://localhost`), then copy the Client ID and create a New Secret. Add them as secrets `TWITCH_CLIENT_ID` and `TWITCH_CLIENT_SECRET`.
6. **First run.** Actions tab → "collect" → Run workflow. After that it runs by itself every 3 hours, and right after any change to the scripts, the settings or the hand-entered data is committed.

Keys stay in GitHub's encrypted secrets; they are never written into the files.

## Daily: the Spindex reading

Spindex's site turns scripts away with a Cloudflare bot check. So instead of GitHub, a scheduled task in the Claude desktop app reads it once a day in the app's own browser. Since 21 December 2026 it takes the exact numbers from the open pages, and a script (`tools/spindex_read.py`) puts them in the computer's own paste file, which the task pushes: `data/manual/spindex-paste.txt` on the PC, `data/manual/spindex-paste-mac.txt` on the Mac. GitHub reads it exactly like a paste by hand. The task's instructions are in `agent/spindex-daily.md`.

- **What it reads, every day.**
  - The studio list: exact 30-day plays of every studio. The 100 biggest, which include Hacksaw and its OpenRGS studios, are saved by name, all of them together as one total, and the full list in the raw text.
  - Hacksaw's own page: exact 30-day plays and the release date of every Hacksaw game. Some casinos offer a game before its release date (early access). The dashboard's new releases use these dates.
  - The daily chart of each new game, from its own page, once per game (at most 8 a day).
  - How many casinos Spindex covers, from the page of Wanted Dead or a Wild (17 in December 2026). When Spindex adds a casino, every studio's plays jump at once; the count shows when that's the reason.
- **When.** Daily at 12:00 on the PC and 13:00 on the Mac, on whichever computer has the Claude app open. If the app was closed at noon, the task runs the next time it opens. A computer that finds today's reading already in the repository stops without opening Spindex, so two computers never read the same day twice.
- **Cost.** Each run is a short Claude session and counts toward your Claude usage.
- **Bot check.** If Spindex shows a bot check ("Verify you are human"), the task stops without clicking it, and that day is skipped.
- **Plays per day.** Spindex's totals cover 30 days. Plays on a single day are the new total minus the previous one, plus the plays of the day that dropped out. The first 30 days (21 November to 20 December 2026) come from the daily charts on Spindex's game pages, read once and kept in `data/manual/spindex-charts/`. The result is in `data/manual/spindex-daily.csv`.
- **Gaps.** After a missed day, the next reading gives the missed days' plays only as a sum, which is split evenly between them and marked. A gap of more than four weeks can't be filled in later.

### Setting it up on the MacBook

The task lives in the Claude app on each computer, so the Mac needs it too. Do this once:

1. On the Mac, open the Claude desktop app, go to the Code tab, and start a session in your home folder.
2. Set that session to Auto mode, using the mode menu next to the message box. The task copies the session's mode, and outside Auto its daily runs stop and wait for clicks.
3. Open `agent/mac-setup.md` on github.com, copy the prompt in it, and paste it into the message box.
4. When the Mac asks you to install developer tools or sign in to GitHub, do that yourself.

The Mac's task runs daily at 13:00, an hour after the PC's. On days both computers are on, the Mac finds the PC's reading and skips.

### By hand, if the task can't run

1. In the repository, open `data/manual/spindex-paste.txt` and click the pencil to edit it.
2. In another tab, open https://spindex.net/providers. Select all (Ctrl+A), copy, and paste it into the file.
3. Click "Next →" on Spindex and do the same for pages 2 to 5, pasting each one below the last. Hacksaw's bigger OpenRGS studios are on pages 3 to 5.
4. Open https://spindex.net/providers/hacksaw-gaming, sorted by **Most Played**. Select all, copy, and paste it below the rest.
5. Commit. A run starts by itself within a minute, and the reading is on the dashboard a minute or two after that.

A reading by hand is a backup only: the page shows rounded numbers and no exact total, so its 30-day plays are saved, but the plays-per-day charts skip it. The next reading by the task fills in the days since the last exact one, split evenly.

The task should read every day: each of its readings adds one day of plays per day. Spindex only shows the latest 30 days, so a gap of more than 30 days can't be filled in later; missed days in between are split evenly.

That run saves every tracked studio's and every Hacksaw game's exact 30-day plays to `data/manual/spindex.csv` and `data/manual/spindex-games.csv`, and `collectors/spindex_per_day.ps1` turns them into plays per day in `data/manual/spindex-daily.csv`. Every Spindex chart on the dashboard shows plays per day over the whole history (from 21 November 2026); percentages are out of every studio on Spindex. The studios saved are the 100 largest plus every studio `config.json` names (Hacksaw, OpenRGS, Stake Engine, the named competitors), however small.

Which studios count as Hacksaw's own games and which as OpenRGS is set in `config.json`: `hacksawOwn`, `openRgs` (studios on OpenRGS now) and `openRgsLeft` (studios that left, with the date they left). When Hacksaw announces a new OpenRGS studio, add its name exactly as Spindex spells it.

`stakeEngine` lists the studios that publish through Stake's Engine (Stake's platform for small studios, more than 2,000 of them). The dashboard always adds them up as one. The list was taken from bonushunt.gg, which marks every studio whose games run on Engine, matched against Spindex's top 100 providers on 14 Dec 2026. A new Engine studio that climbs into Spindex's top 100 needs adding.

## Checking Spindex against Hacksaw's reports

The dashboard's last card puts Spindex next to what Hacksaw itself reports each quarter:
- **How GGR splits across its games** (game 1, games 2–5, games 6–10, the rest), against the same split of Spindex's plays. For a whole quarter, Spindex's plays per day are added up and games are ranked over the quarter, as in the report.
- **Growth in average daily rounds played,** against Hacksaw's plays per day on Spindex, its spins per day at Stake and its revenue. All are shown as the change on the quarter before.

Plays aren't GGR, since bet sizes differ by game, and Spindex covers only 17 crypto casinos, so the two won't match exactly. What matters is whether the gap holds steady. Spindex's exact readings start on 21 December 2026 (plays per day from 21 November 2026), so they cover only part of Q4 2026; Q1 2027 is the first full quarter.

**After each report,** add its figures to `data/manual/quarterly.csv`, dated the quarter's last day, and the dates of the next reports to `reportDates` in `config.json`. Claude can do this from the PDF. The table under Sources on the dashboard says when the next report is due, and when one is out but not entered yet.
- `revenue_meur`, series `Hacksaw`: the quarter's revenue in millions of euros.
- `ggr_share_pct`, series `Game 1`, `Games 2-5`, `Games 6-10` and `Other`: the "GGR per game title" chart.
- `top10_ggr_share_pct`, series `Hacksaw`: the top 10 games' share of GGR, from the text, for example "43% (57)". The figure in brackets is the same quarter a year earlier.
- `rounds_per_day_yoy_pct`, series `Hacksaw`: how much more rounds were played per day than in the same quarter a year earlier, from the text, in percent. The dashboard works out the change on the quarter before from it and marks it ≈.
- `rounds_per_day_12m_index`, series `Hacksaw`: the "Average daily number of rounds played (indexed)" chart. Since the Q1 2026 report it shows the average of the last 12 months. First check that the quarters already saved still have the same values. If they don't, Hacksaw has rebased the index: save the new values under another series name.
- `rounds_per_day_index`, series `Hacksaw`: the same chart in the reports up to 2025, when it showed single quarters (Q1 2024 to Q4 2025). Never mix it with the 12-month one.

Everything up to the Q3 2026 report is in. In the 2025 year-end report, the index chart gives +38% for Q4 2025 on Q4 2024, while the text says +36%. The chart's figures are saved as printed.

## Adding things

- **A number by hand** (regulator statistics, a peer's quarterly results): add a line to `data/manual/quarterly.csv` in the format `date,source,metric,series,value`, e.g. `2026-09-30,ukgc,online_slots_ggy_gbp_m,UK,123.4`. Ask Claude to add a chart for it.
- **An event:** add a line to `data/manual/events.csv`: `date,region,channel,event,url`, where channel is `regulated`, `crypto` or `company`.
- **A new automatic source:** add a script to `collectors/` that writes rows with the same five columns (`time,source,metric,series,value`) to its own file in `data/`. `run.ps1` runs every script in that folder; one failing does not stop the others.

## Preview on your PC

Run `powershell -ExecutionPolicy Bypass -File tools/serve.ps1` and open http://localhost:8080. `run.ps1` collects fresh data locally (Kick and Twitch are skipped unless their keys are set as environment variables).

## Files

- `run.ps1`: runs all collectors, then `build.ps1`
- `build.ps1`: rolls the data up to one value per series per day (plus every single Kick and Twitch reading), leaves out what the dashboard doesn't use, and writes `docs/data.js`
- `collectors/`: one script per source
- `data/`: collected data (`data/manual/` is typed in by hand)
- `docs/index.html`: the dashboard
- `.github/workflows/collect.yml`: the 3-hourly schedule
