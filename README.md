# Hacksaw tracker

A rough, free signal for two questions about Hacksaw AB:

1. **Market share:** are Hacksaw's slots holding, gaining or losing share of play?
2. **Market growth:** is slot gambling growing, and is it moving between crypto sites and licensed ones?

Everything runs on GitHub's servers every 3 hours. Your PC can be off, and no Claude usage is involved.

## What it tracks

| Source | What | How | Needs |
|---|---|---|---|
| Spindex | Share of slot plays on 9 crypto casinos (Stake, Stake.us, Rainbet, Roobet, Gamdom, Shuffle, MyPrize, Duelbits, Winna), with Hacksaw's own games and its OpenRGS studios kept apart; 30-day plays of each Hacksaw game | Manual: weekly copy-paste (see below) | Nothing |
| Kick API | Slots & Casino viewers, by stream language, and as a share of all Kick viewing | Automatic | Kick developer keys |
| Twitch API | Slots + Virtual Casino viewers (Twitch allows only licensed gambling sites) | Automatic | Twitch developer keys (optional) |
| Tranco | Web popularity rank of crypto casino sites | Automatic | Nothing |
| CoinGecko | Bitcoin price, as a control | Automatic | Nothing |
| Hacksaw reports | Quarterly revenue | Manual: `data/manual/quarterly.csv` | Nothing |
| Events | Regulation changes, company news; drawn as numbered dashed lines on every chart | Manual: `data/manual/events.csv` | Nothing |

Spindex's terms forbid automated scraping without their permission, so its numbers go in by hand. If Spindex gives you permission or an API, the copy-paste step can be replaced with an automatic collector.

**What Spindex's numbers are.** Spindex records bets from the public bet feeds of those 9 casinos ([its method page](https://spindex.net/methodology)). A "play" is one bet, whatever its size, so a 20-cent spin counts the same as a $1,000 one. Licensed casinos aren't covered, so studios that sell mostly to them look small here. Public feeds leave some bets out, and Spindex says coverage shifts when a casino's feed changes, so a sudden jump for every provider at once is more likely a feed change than real play.

**Where the data is kept.** Every run adds its readings to the files in `data/` and commits them, so the full history lives in this repository, not on any PC or in any chat. Data files only ever grow: a run that would make one shorter stops without saving.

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

## Weekly: add a Spindex reading

1. In the repository, open `data/manual/spindex-paste.txt` and click the pencil to edit it.
2. In another tab, open https://spindex.net/providers. Select all (Ctrl+A), copy, and paste it into the file.
3. Click "Next →" on Spindex and do the same for pages 2 to 5, pasting each one below the last. Hacksaw's bigger OpenRGS studios are on pages 3 to 5.
4. Open https://spindex.net/providers/hacksaw-gaming and click **New Releases** (above the game list). Select all, copy, and paste it below the rest. Then click **Most Played** and do the same.
5. Commit. A run starts by itself within a minute, and the reading is on the dashboard a minute or two after that.

Once a week is enough: every Spindex number is a 30-day total, so each paste already covers the past month. Don't skip more than three weeks in a row, though. Spindex only shows the latest 30 days, so a gap of more than 30 days can't be filled in later.

That run reads every provider's and every game's 30-day plays into `data/manual/spindex.csv` and `data/manual/spindex-games.csv` and empties the paste file. The New Releases list also records which games are newest. Shares are out of the 20 biggest providers' combined plays, so page 1 alone still updates the main share chart; the OpenRGS chart just skips that week.

Which studios count as Hacksaw's own games and which as OpenRGS is set in `config.json`: `hacksawOwn`, `openRgs` (studios on OpenRGS now) and `openRgsLeft` (studios that left, with the date they left). When Hacksaw announces a new OpenRGS studio, add its name exactly as Spindex spells it.

## Adding things

- **A number by hand** (regulator statistics, a peer's quarterly results): add a line to `data/manual/quarterly.csv` in the format `date,source,metric,series,value`, e.g. `2026-09-30,ukgc,online_slots_ggy_gbp_m,UK,123.4`. It shows up in the "Latest values" table; ask Claude to add a chart for it.
- **An event:** add a line to `data/manual/events.csv`: `date,region,channel,event,url`, where channel is `regulated`, `crypto` or `company`.
- **A new automatic source:** add a script to `collectors/` that writes rows with the same five columns (`time,source,metric,series,value`) to its own file in `data/`. `run.ps1` runs every script in that folder; one failing does not stop the others.

## Preview on your PC

Run `powershell -ExecutionPolicy Bypass -File tools/serve.ps1` and open http://localhost:8080. `run.ps1` collects fresh data locally (Kick and Twitch are skipped unless their keys are set as environment variables).

## Files

- `run.ps1`: runs all collectors, then `build.ps1`
- `build.ps1`: rolls the data up to one value per series per day (plus every Kick and Twitch reading of the last 3 weeks) and writes `docs/data.js`
- `collectors/`: one script per source
- `data/`: collected data (`data/manual/` is typed in by hand)
- `docs/index.html`: the dashboard
- `.github/workflows/collect.yml`: the 3-hourly schedule
