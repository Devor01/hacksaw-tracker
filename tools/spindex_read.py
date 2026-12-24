#!/usr/bin/env python3
"""Turns the daily task's Spindex reading into the paste file, without anyone retyping a number.

The task opens Spindex's pages in the Claude app's browser and runs one read-only line of code in each
(agent/spindex-daily.md). The app keeps every result on this computer, in the session's log or, when it is long, in a
file next to it. This script finds those results, checks that they are complete, and writes the paste file that
collectors/spindex_paste.ps1 reads on GitHub. It never goes online.

  python3 -I tools/spindex_read.py check                       what was found, and which new games need their chart read
  python3 -I tools/spindex_read.py write <paste file> [casinos]

What the code in the pages returns:
  SPXSTUDIOS|<time>|<studios with plays>|<sum of plays>        then name|slug|demos|plays per line, then SPXEND
  SPXGAMES|<time>|<studio>|<games>|<sum of plays>              then name|slug|plays|release date per line, then SPXEND
  SPXCHART|<time>|<slug>|<label>|<label>|...|<heights>         one line per game page
"""
import csv, datetime as dt, glob, json, os, re, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAX_AGE_H = 3          # results older than this belong to another run
TOP = 100              # studios saved by name; the rest are kept in the raw text and in the total
OWN = 'Hacksaw Gaming'


def fail(msg):
    sys.exit('STOP: ' + msg)


def strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for v in value.values():
            yield from strings(v)
    elif isinstance(value, list):
        for v in value:
            yield from strings(v)


def results():
    """Every piece of text from the browser in the recent sessions on this computer."""
    base = os.path.expanduser('~/.claude/projects')
    since = time.time() - MAX_AGE_H * 3600
    for path in glob.glob(base + '/*/*/tool-results/*.txt') + glob.glob(base + '/*/*.jsonl'):
        try:
            if os.path.getmtime(path) < since:
                continue
            with open(path, encoding='utf-8') as f:
                docs = [f.read()] if path.endswith('.txt') else [l for l in f if 'SPX' in l]
        except OSError:
            continue
        for d in docs:
            if 'SPX' not in d:
                continue
            try:
                o = json.loads(d)
            except ValueError:
                continue
            if isinstance(o, dict) and o.get('type') != 'user':
                continue                                   # only results, never the code that was sent
            for s in strings(o):
                for m in re.finditer(r'"(SPX(?:STUDIOS|GAMES|CHART)\|(?:[^"\\]|\\.)*)"', s):
                    try:
                        yield json.loads('"' + m.group(1) + '"').rstrip()
                    except ValueError:
                        pass


def recent(stamp):
    try:
        t = dt.datetime.fromisoformat(stamp.replace('Z', '+00:00'))
    except ValueError:
        return False
    return abs((dt.datetime.now(dt.timezone.utc) - t).total_seconds()) < MAX_AGE_H * 3600


def load():
    studios = games = None
    charts = {}
    for text in results():
        head, *lines = text.split('\n')
        h = head.split('|')
        if len(h) < 4 or not recent(h[1]):
            continue
        if h[0] == 'SPXCHART':
            if h[2] not in charts or h[1] > charts[h[2]][0]:
                charts[h[2]] = (h[1], h[3:])
            continue
        if not lines or lines[-1].strip() != 'SPXEND':
            continue                                       # cut off
        rows = [l.rsplit('|', 3) for l in lines[:-1]]
        if any(len(r) != 4 for r in rows):
            continue
        if h[0] == 'SPXSTUDIOS':
            if len(rows) == int(h[2]) and sum(int(r[3]) for r in rows) == int(h[3]) and (not studios or h[1] > studios[0]):
                studios = (h[1], rows)
        elif h[2] == 'hacksaw-gaming':
            if len(rows) == int(h[3]) and sum(int(r[2]) for r in rows) == int(h[4]) and (not games or h[1] > games[0]):
                games = (h[1], rows)
    if not studios:
        fail('no complete reading of the studio list found')
    if not games:
        fail("no complete reading of Hacksaw's game list found")
    if studios[0][:10] != games[0][:10]:
        fail('the two pages were read on different UTC days')
    if len(studios[1]) < 500 or len(games[1]) < 250:
        fail(f'only {len(studios[1])} studios and {len(games[1])} games: too few')
    # The studio list is always live, but the site can hand out a saved copy of a studio's page from an earlier day. Then
    # its games don't add up to the studio's total: leave them out today, and tomorrow's reading catches up.
    own, added = sum(int(r[3]) for r in studios[1] if r[0] == OWN), sum(int(r[2]) for r in games[1])
    if abs(own - added) > 0.0005 * own:
        print(f"NOTE: Hacksaw's page was an old copy (its games add up to {added:,}, the studio list says {own:,}); saving the studios only")
        games = (games[0], [])
    return studios, games, charts


def history():
    """Game and studio names that already have daily plays."""
    path = os.path.join(ROOT, 'data/manual/spindex-daily.csv')
    g, s = set(), set()
    if os.path.exists(path):
        with open(path, encoding='utf-8-sig') as f:
            for r in csv.DictReader(f):
                if r['metric'] == 'game_plays_day':
                    g.add(r['series'])
                elif r['metric'] == 'plays_day':
                    s.add(r['series'])
    return g, s


MONTHS = {m: i + 1 for i, m in enumerate('Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split())}


def decode(fields, total, read_day):
    """Daily plays from a chart: {date: plays}, or None when its days can't be placed. Spindex leaves out days with no
    plays, so a chart is only used when it has a point for every day between its first and last date."""
    heights = [float(y) for y in fields[-1].split()]
    dates = [re.fullmatch(r'([A-Z][a-z]{2}) (\d+)', x) for x in fields[:-1]]
    dates = [dt.date(read_day.year, MONTHS[m[1]], int(m[2])) for m in dates if m]
    dates = [d if d <= read_day else d.replace(year=d.year - 1) for d in dates]
    if len(dates) != 2 or (dates[1] - dates[0]).days + 1 != len(heights):
        return None
    up = [77 - y for y in heights]
    if min(up) < 0 or sum(up) <= 0:
        return None
    m = re.search(r'([\d.,]+)([KM]?) over', ' '.join(fields))
    label = float(m[1].replace(',', '')) * {'': 1, 'K': 1e3, 'M': 1e6}[m[2]] if m else 0
    if dates[1] != read_day - dt.timedelta(1):
        total = label                                      # an old copy of the page: its own, rounded total
    elif abs(label - total) > 0.06 * total:
        return None                                        # another game's chart (Spindex mixes up a few pages)
    return {dates[0] + dt.timedelta(i): u * total / sum(up) for i, u in enumerate(up)}


def config_studios():
    """Studio names config.json lists: Hacksaw, OpenRGS (now and left), Stake Engine and the named competitors."""
    path = os.path.join(ROOT, 'config.json')
    if not os.path.exists(path):
        return set()
    with open(path, encoding='utf-8') as f:
        c = json.load(f)
    return set(c.get('hacksawOwn', [])) | set(c.get('openRgs', [])) | set(c.get('openRgsLeft', {})) | set(c.get('stakeEngine', [])) | set(c.get('shareProviders', []))


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ('check', 'write'):
        sys.exit(__doc__)
    (stamp, studios), (_, games), charts = load()
    day = dt.date.fromisoformat(stamp[:10])
    known, tracked = history()
    tracked |= config_studios()   # always save the studios config.json names, however small
    new = [r for r in games if known and f'{OWN}|{r[0]}' not in known and int(r[2]) >= 300]
    print(f'reading of {stamp}: {len(studios)} studios with {sum(int(r[3]) for r in studios):,} plays, {len(games)} Hacksaw games')
    if sys.argv[1] == 'check':
        for r in sorted(new, key=lambda r: -int(r[2]))[:8]:
            if r[1] not in charts:
                print(f'READ CHART https://spindex.net/slot-demos/{r[1]}')
        return
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    studios.sort(key=lambda r: -int(r[3]))
    out = []
    for i, r in enumerate(studios):
        if i < TOP or r[0] in tracked:
            out += [r[0], f'{int(r[2]):,} demos · {int(r[3]):,} plays']
    out.append(f'TOTAL | {len(studios)} | {sum(int(r[3]) for r in studios)}')
    if games:
        out.append(f'All {OWN} Games')
        for r in sorted(games, key=lambda r: -int(r[2])):
            out += [r[0], f'{int(r[2]):,}', '30-DAY PLAYS']
        out.append('Page 1 of 1')
    dated = {}
    path = os.path.join(ROOT, 'data/manual/spindex-games.csv')
    with open(path, encoding='utf-8-sig') as f:
        for r in csv.DictReader(f):
            if r['metric'] == 'game_release_date':
                dated[r['series'].split('|', 1)[1]] = str(int(float(r['value'])))
    for r in games:
        rel = r[3][:10] if re.match(r'(19[89]|20)\d', r[3]) else ''
        if rel and dated.get(r[0]) != rel.replace('-', ''):
            out.append(f'RELEASED | {OWN} | {r[0]} | {rel}')
    for r in new:
        if r[1] in charts:
            d = decode(charts[r[1]][1], int(r[2]), day)
            for k in sorted(d or {}):
                out.append(f'DAY | {OWN} | {r[0]} | {k} | {d[k]:.1f}')
    if len(sys.argv) > 3 and re.fullmatch(r'\d{1,3}', sys.argv[3]):
        out.append(f'CASINOS LISTED | {sys.argv[3]}')
    for r in studios:                                      # not turned into rows, but kept in the raw archive
        out.append('ALL | ' + ' | '.join(r))
    text = '\n'.join(out) + '\n'
    with open(sys.argv[2], 'w', encoding='utf-8') as f:
        f.write(text)
    with open(sys.argv[2], encoding='utf-8') as f:
        if f.read() != text:
            fail('the paste file does not read back the same')
    print(f'wrote {len(out)} lines to {sys.argv[2]}')


if __name__ == '__main__':
    main()
