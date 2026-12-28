"""Turns what test.sh found into rows for data/casinos/checks.csv (time,source,metric,series,value).
metric: what the casino's own pages showed. has = a Hacksaw game; lead = only in its page list, or on a page that doesn't say which country it is
for; hint = something that looks like Hacksaw; none = other studios' games only; nothing = no games at all; unread = no page could be read.
series: test|country|casino|page|game|why a page couldn't be read. value: how many other studios and well-known games were named there."""
import csv, sys
from common import *
RANK = ['unread', 'nothing', 'none', 'hint', 'lead', 'has']
out = csv.writer(sys.stdout, lineterminator='\n'); out.writerow('time,source,metric,series,value'.split(',')); t = now()
def row(metric, series, value): out.writerow([t, 'casinos', metric, '|'.join(re.sub(r'[|\s]+', ' ', str(x)).strip() for x in [sys.argv[1]] + series), value])
def text(f): return (ROOT / f).read_text(encoding='utf-8', errors='replace').strip() if (ROOT / f).exists() else ''
works = 'Example Domain' in text('control/1.html')
row('browser_works', ['example.com', '' if works else (text('control/1.err').splitlines() or ['no browser found'])[-1][:200]], int(works))
row('exit_code', [(text('log.txt').splitlines() or [''])[-1][:200]], text('code.txt') or 1)
R = rows('receipts.csv')
for s in csv.DictReader(open(ROOT / 'test-sites.csv', encoding='utf-8')):
    x = [r for r in R if (r['site'], r['country']) == (s['site'], s['country'])]; b = max(x, key=lambda r: RANK.index(r['result'])) if x else {}
    row(b.get('result', 'unread'), [s['country'], s['site'], b.get('page_url', ''), b.get('game', ''), ' / '.join(dict.fromkeys(r['note'] for r in x if r['result'] == 'unread' and r['note'])) if x else 'not reached'], b.get('others') or 0)
