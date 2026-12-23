# Background and finished tests

Moved out of CLAUDE.md on 23 Dec 2026, word for word, to keep that file short. These are facts and results to look up when
they matter. The rules and the decisions that still apply are in CLAUDE.md.

## What Spindex's pages hold

- What its pages hold (checked 21 Dec 2026 in the built-in browser). Exact numbers are in the page's own data
  (`self.__next_f`), rounded only on screen:
  - /providers: all 1,341 studios with 30-day plays (760 have any). /providers/hacksaw-gaming: all 280 Hacksaw games
    with 30-day plays and release dates. /slot-demos: the 500 biggest games of all studios, 76% of all plays.
  - Only game pages have a Daily Plays chart: the 30 full days up to yesterday, adding up to the 30-day total. A
    day can also be worked out without it: today's 30-day total, minus yesterday's, plus the day that dropped out
    (matched on Le Gift Grabber, 18–21 Dec). So each chart needs reading only once.
  - /providers is always live. Studio and game pages are saved copies, up to an hour old, or days old when nobody has
    visited; the first visit gets the old copy and starts a new one, which shows about an hour later. So compare a
    studio's games with its total on /providers. A few game pages show another game's chart (Floating Dragon).

## How much of Stake Spindex records

- Spindex holds very little from Stake: roughly 0.1% of its spins (worked out 21 Dec 2026). Wanted Salvation, which
  only Stake has (SlotCatalog), shows 0.11%; HACKED Hand of Anubis about 0.07% before the other casinos got it on
  9 Dec; the Stake Engine studios at least 0.11% (18 of more than 2,000 counted). A typical Hacksaw game shows 3.7%. So
  roughly 8% of Spindex's plays, and 4% of Hacksaw's, come from Stake: the two sources cover different casinos.
  About ten more Hacksaw games show 0.05–0.24% and look Stake-only, but that isn't confirmed.

## The rounded Spindex readings of 12–21 Dec 2026

- The rounded readings of 12–21 Dec 2026 were moved to data/archive/spindex-rounded/ on 22 Dec (the owner asked for
  the new data to replace them). data/manual/spindex.csv and spindex-games.csv start with the exact reading of
  21 Dec 2026 (taken in the browser that night, data/manual/spindex-charts/2026-12-21-totals.txt), so the
  per-day data starts on 21 Nov.

## Do Spindex and Stake agree?

- Spindex and Stake agree on which Hacksaw games rise or fall over 7 days (correlation 0.66, 17 games that were out
  all month), not over one day (0.14). On 12 Dec 2026 Spindex probably missed part of the day: plays fell about 40%
  while Stake's rose 8%.

## Bonushunt tests

- **Bonushunt tests (16–21 Dec 2026, finished; results on the branch bonushunt-fill-test):** read every 30 minutes,
  16 to 20 Dec were each final 3.5 to 4.9 hours after their end, so the collector's wait went from 15 to 8 hours on
  19 Dec. Per game, every game came back in 74 of 77 readings for 24 hours, 77 for 7 days and 76 for 30 days, and
  the games added up to the studio's total within 1.9% (24 hours) or 0.15% (7 and 30 days).

## Why Spindex's Stake Engine figures are too low

- Spindex's Stake Engine figures carry a yellow box, "Spindex records very little of the play at Stake, so its Stake
  Engine figures are far too low", that opens on click to the full explanation, worked out from the data at each build.
  Rewritten on 22 Dec 2026: the user had been right since 16 Dec that the comparison itself explains the gap. Spindex records
  about 1 in 900 of Stake's spins; the other studios' plays come from its 16 other casinos, and Engine games run
  almost only at Stake. Proof in the box: Wanted Salvation, a Hacksaw game only Stake has, shows the same rate (0.12
  per 100 against 0.11). Not Spindex's fault, so never call its figures unreliable.

## How the first 30 days of plays per day were read

- **Plays per day (built 21 Dec 2026, "option 4", chosen by the user).** Code in the open Spindex page read the chart
  of every game with 300 or more plays in 30 days from the 200 largest studios, one page every 2 seconds, which the
  user approved for that one job only. The charts are in data/manual/spindex-charts/ (never delete them);
  tools/spindex_first_days.py turned them into the first 30 days of data/manual/spindex-daily.csv, from 21 Nov 2026.
  From then on spindex_per_day.ps1 adds a day per reading.
