#!/usr/bin/env python3
"""Builds the first 30 days of data/manual/spindex-daily.csv from the game charts read once in December 2026.

  python3 -I tools/spindex_first_days.py <charts file> <exact totals file> <out csv>

Charts file (data/manual/spindex-charts/): one line per game, slug|label|label|...|heights|when it was read and from which
copy. Totals file: STUDIO|name|slug|demos|plays, GAME|studio slug|game slug|plays and OWN|name|slug|plays|release lines.

A chart is a drawing without numbers: 0 plays is height 77, and heights are proportional to plays. Spindex leaves out days
without plays, so a chart is used only when it has a point for every day between its first and last date.
What no usable chart covers (games under 300 plays a month, charts with gaps, studios outside the 200 largest) keeps its
exact 30-day total and is spread over the days like the rest of its studio, or like the whole site when the charts
cover less than half of the studio.
"""
import csv, datetime as dt, re, sys

MONTHS = {m: i + 1 for i, m in enumerate('Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split())}
OWN, OWN_SLUG, ALL = 'Hacksaw Gaming', 'hacksaw-gaming', 'All studios'
SAVED = 100            # studios saved by name


def count(text):
    n = re.search(r'([\d.,]+)\s*([KM]?)', text)
    return float(n[1].replace(',', '')) * {'': 1, 'K': 1e3, 'M': 1e6}[n[2]]


def read_chart(line, first_read):
    """-> (slug, {date: height above 0}, total on the label, peak on the label), or (slug, None, total, peak)."""
    f = line.rstrip('\n').split('|')
    heights = next((x for x in f[1:] if re.fullmatch(r'\d+\.\d+( \d+\.\d+)*', x)), '').split()
    dates = [re.fullmatch(r'([A-Z][a-z]{2}) (\d+)', x) for x in f[1:]]
    dates = [dt.date(first_read.year, MONTHS[m[1]], int(m[2])) for m in dates if m]
    total = count(next(x for x in f[1:] if ' over ' in x))
    peak = count(next(x for x in f[1:] if x.startswith('Peak')))
    up = [77 - float(y) for y in heights]
    if len(dates) == 1:
        dates *= 2
    if len(dates) != 2 or (dates[1] - dates[0]).days + 1 != len(up) or min(up) < 0:
        return f[0], None, total, peak
    return f[0], {dates[0] + dt.timedelta(i): u for i, u in enumerate(up)}, total, peak


def build(charts_path, totals_path, read_day):
    window = [read_day - dt.timedelta(30 - i) for i in range(30)]
    studios, games, own = [], {}, []
    for l in open(totals_path, encoding='utf-8'):
        f = l.rstrip('\n').split('|')
        if f[0] == 'STUDIO':
            studios.append(('|'.join(f[1:-3]), f[-3], int(f[-1])))
        elif f[0] == 'GAME':
            games[f[2]] = (f[1], int(f[3]))
        elif f[0] == 'OWN':
            own.append(('|'.join(f[1:-3]), f[-3], int(f[-2])))
    own_total = {slug: n for _, slug, n in own}
    daily, why = {}, {'used': 0, 'gaps': 0, 'old copy': 0, 'label off': [], 'peak off': []}
    for l in open(charts_path, encoding='utf-8'):
        slug, up, total, peak = read_chart(l, read_day)
        if slug not in games:
            continue
        exact = own_total.get(slug, games[slug][1])
        if up is None:
            why['gaps'] += 1
            continue
        if min(up) < window[0] or ('STALE' in l and max(up) < window[-1]) or abs(total - exact) > max(0.006 * exact, 0.06 * 10 ** (len(str(int(exact))) - 1)):
            why['old copy'] += 1
            why['label off'].append((slug, total, exact))
            continue
        s = sum(up.values())
        daily[slug] = [up.get(d, 0) * exact / s for d in window]
        if abs(max(daily[slug]) - peak) > max(1, 0.06 * peak):
            why['peak off'].append((slug, round(max(daily[slug])), peak))
        why['used'] += 1
    site = [sum(v[i] for v in daily.values()) for i in range(30)]
    covered = sum(site)
    by_studio = {}
    for slug, v in daily.items():
        by_studio.setdefault(games[slug][0], []).append(v)

    def spread(total, charted):
        """The charted days plus the rest of the total, spread like them (or like the site)."""
        c = [sum(v[i] for v in charted) for i in range(30)] if charted else [0.0] * 30
        rest = total - sum(c)
        shape = c if total and sum(c) >= 0.5 * total else site
        return [a + rest * b / sum(shape) for a, b in zip(c, shape)]

    studio_days = {name: spread(n, by_studio.get(slug, [])) for name, slug, n in studios}
    every = [sum(v[i] for v in studio_days.values()) for i in range(30)]
    own_shape = [sum(v[i] for v in by_studio.get(OWN_SLUG, [])) for i in range(30)]
    game_days = {}
    for name, slug, n in own:
        game_days[name] = daily.get(slug) or [n * b / sum(own_shape) for b in own_shape]
    total = sum(n for _, _, n in studios)
    why['share of plays from charts'] = covered / total
    why['Hacksaw from charts'] = sum(own_shape) / sum(n for _, _, n in own)
    return window, studios, studio_days, every, game_days, own, why, daily


def config_studios():
    """Studio names config.json lists: Hacksaw, OpenRGS (now and left), Stake Engine and the named competitors."""
    import json, os
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'config.json')
    if not os.path.exists(path):
        return set()
    c = json.load(open(path, encoding='utf-8'))
    return set(c.get('hacksawOwn', [])) | set(c.get('openRgs', [])) | set(c.get('openRgsLeft', {})) | set(c.get('stakeEngine', [])) | set(c.get('shareProviders', []))


def main():
    charts, totals, out = sys.argv[1:4]
    read_day = dt.date.fromisoformat(re.search(r'\d{4}-\d\d-\d\d', totals.split('/')[-1])[0])
    window, studios, studio_days, every, game_days, own, why, daily = build(charts, totals, read_day)
    rows = []
    keep = config_studios()   # every studio config.json names is saved too, however small (OpenRGS, 22 Dec 2026)
    top = [s for i, s in enumerate(sorted(studios, key=lambda s: -s[2])) if i < SAVED or s[0] in keep]
    for name, v in [(ALL, every)] + [(n, studio_days[n]) for n, _, _ in top]:
        rows += [(d.isoformat(), 'spindex', 'plays_day', name, x) for d, x in zip(window, v)]
    for name, slug, n in own:
        v = game_days[name]
        first = next((i for i, x in enumerate(v) if x > 0), 29)   # days before a game was out are left out
        rows += [(d.isoformat(), 'spindex', 'game_plays_day', f'{OWN}|{name}', x) for d, x in list(zip(window, v))[first:]]
    with open(out, 'w', newline='', encoding='utf-8') as f:
        w = csv.writer(f, quoting=csv.QUOTE_ALL, lineterminator='\n')
        w.writerow(['time', 'source', 'metric', 'series', 'value'])
        for r in rows:
            w.writerow(r[:4] + (f'{max(0, r[4]):.1f}'.replace('.0', '') if f'{r[4]:.1f}'.endswith('.0') else f'{max(0, r[4]):.1f}',))
    print(f'{len(rows)} rows, {window[0]} to {window[-1]}')
    for k, v in why.items():
        print(f'  {k}: {len(v)} {v[:6]}' if isinstance(v, list) else f'  {k}: {v:.2%}' if isinstance(v, float) else f'  {k}: {v}')
    h = studio_days[OWN]
    for i in (0, 10, 21, 22, 28, 29):
        print(f'  {window[i]}: Hacksaw {h[i]:,.0f} of {every[i]:,.0f} = {h[i] / every[i]:.2%}')


if __name__ == '__main__':
    main()
