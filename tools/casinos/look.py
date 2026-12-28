"""Looks for Hacksaw on a site: its own page list, then the pages behind it or behind its front page, then a browser for what a script can't
read. Every step leaves a receipt. bash run.sh LIST.csv NAME     (columns site, country; NAME says which computer looked)
bash run.sh found NAME = opens the pages that searches found, at casinos without proof"""
import collections, concurrent.futures as cf, csv, html, re, sys, time, urllib.parse
from common import *
from verify import receipt, unread
RANK = ['unread', 'nothing', 'none', 'hint', 'lead', 'has']

def page_list(s, end):                         # -> the pages the site itself lists, why not, the name it answers to
    for h in (['www.' + s, s] if s.count('.') < 2 or s.endswith('.co.uk') else [s, 'www.' + s]):
        ok, why, txt = robots('https://%s/' % h)
        if 'could not' not in why: break
    if not ok: return [], why, ''
    q = re.findall(r'(?im)^\s*sitemap:\s*(\S+)', txt) or ['https://%s/sitemap.xml' % h, 'https://%s/sitemap_index.xml' % h]; out, seen = [], set()
    while q and len(seen) < 22 and time.time() < end:
        u = q.pop(0)
        if u in seen or not u.startswith('http'): continue
        seen.add(u)
        if 'forbids' in robots(u)[1]: continue     # a list the site itself names may be read, also when it is kept at another address
        st, d, _ = get(u, wait=9); x = d.decode('utf-8', 'replace') if st == 200 else ''
        L = [l.strip().replace('&amp;', '&') for l in re.findall(r'<loc>\s*(?:<!\[CDATA\[)?\s*([^<\]]+)', x)]
        if '<sitemapindex' in x[:3000].lower(): q = sorted(set(L), key=lambda l: 0 if re.search(r'(?i)game|slot|casino|spiel|juego|play|automat|provider', l) else 1)[:20] + q
        else: out += [l for l in L if on_site(l, s)]
    return list(dict.fromkeys(out)), '' if out else 'no page list found', h

def links(d, u, s):                            # the pages of the same site that this page links to
    L = [urllib.parse.urljoin(u, html.unescape(h).strip()).split('#')[0] for h in re.findall(r'(?i)<a\b[^>]*?\bhref\s*=\s*["\']([^"\'>]+)', d.decode('utf-8', 'replace'))]
    return [l for l in dict.fromkeys(L) if l.startswith('http') and on_site(l, s)]

def choose(L, country, s, lobby=False):        # the pages most likely to settle it: Hacksaw's own page, its games, a list of studios, all slots
    fit = [l for l in L if not unfit(l, country, s)]; path = lambda l: urllib.parse.urlsplit(l).path
    def order(l): g, p = title(last(l)), slug(last(l)); return (0 if p in ('hacksaw', 'hacksaw-gaming', 'hacksaw-slots', 'hacksaw-gaming-slots') else 1 if g and slug(g) in OWN else 2 if g and several(g) else 3 if g else 4, len(l))
    return (sorted((l for l in fit if title(last(l)) or 'hacksaw' in slug(l.split('//')[-1])), key=order) or sorted((l for l in fit if LISTS.search(path(l))), key=len) or (sorted((l for l in fit if LOBBY.search(path(l))), key=lambda l: ('slot' not in l and 'automat' not in l and 'tragaperras' not in l, len(l))) if lobby else []))[:3]

def read(u, s, country, by):                   # one page by script -> what it shows, its address, the page
    ok, why, _ = robots(u)
    if ok:
        st, d, fin = get(u, 4_000_000, 15)
        if st == 200 and on_site(fin, s): return receipt('page', s, country, fin, d, by), fin, d
        why = 'led to another site' if st == 200 else 'answered %s' % st
    return unread('page', s, country, u, why, by), u, b''

def look(s, country, by):                      # -> site, country, best result, pages for the browser
    try:
        L, why, h = page_list(s, time.time() + 25); later, P = [], choose(L, country, s)
        best = receipt('page list', s, country, 'https://%s/' % s, '\n'.join(L).encode(), by) if L else unread('page list', s, country, 'https://%s/' % s, why, by)
        if h and not P:                        # no useful page list: the front page, and what it links to
            r, fin, d = read('https://%s/' % h, s, country, by); best = max(best, r, key=RANK.index)
            if r == 'has': return s, country, r, []
            P = choose(links(d, fin, s) + L, country, s, True)[:2]
            if d and not P: later.append(fin)
        for u in P:
            r, fin, _ = read(u, s, country, by); best = max(best, r, key=RANK.index)
            if r == 'has': return s, country, r, []
            if r != 'unread': later.append(fin)                    # maybe the page builds itself in a browser
        return s, country, best, later[:1] if best == 'lead' else later[:2]
    except Exception as x: return s, country, unread('page', s, country, 'https://%s/' % s, 'stopped: %s %s' % (type(x).__name__, x), by), []

def follow(r, by):                             # a page that a search found: open it once
    try: x, fin, _ = read(r['page_url'], r['site'], r['country'], by); return r['site'], r['country'], x, [] if x in ('has', 'unread') else [fin]
    except Exception as e: return r['site'], r['country'], unread('page', r['site'], r['country'], r['page_url'], 'stopped: %s %s' % (type(e).__name__, e), by), []

def found():                                   # pages from a search that weren't opened yet, at casinos without proof
    R = [r for r in rows('receipts.csv') if r['rules'] == RULES]; bare = lambda u: re.sub(r'^https?://(www\.)?|/$', '', u)
    seen = {bare(r['page_url']) for r in R if r['how'] in ('page', 'browser')}; done = {(r['site'], r['country']) for r in R if r['result'] == 'has'}
    return list({(r['site'], r['country']): r for r in R if r['how'] == 'search' and r['result'] == 'lead' and bare(r['page_url']) not in seen and (r['site'], r['country']) not in done}.values())

def write(work, L): (work / 'browser.txt').write_text(''.join('%s\t%s\t%s\n' % l for l in L), encoding='utf-8')

def first(f, by, work):
    T, go = (found(), lambda r: follow(r, by)) if f == 'found' else (list(csv.DictReader(open(ROOT / f, encoding='utf-8'))), lambda t: look(t['site'], t['country'], by)); t0 = time.time()
    with cf.ThreadPoolExecutor(20) as ex: R = list(ex.map(go, T))
    write(work, [(u, s, c) for s, c, _, L in R for u in L])
    print('by script:', len(R), 'sites,', dict(collections.Counter(r for _, _, r, _ in R)), 'in %d s' % (time.time() - t0), flush=True)

def second(n, by, work):                       # takes in what the browser built. From a front page it may go on to two more pages
    n, got, more = int(n), {}, []
    for i, l in enumerate((work / 'browser.txt').read_text(encoding='utf-8').splitlines(), 1):
        u, s, c = l.split('\t'); f = work / ('pages%d' % n) / ('%d.html' % i); d = f.read_bytes() if f.exists() else b''
        r = receipt('browser', s, c, u, d, by) if len(d) > 200 else unread('browser', s, c, u, 'the browser returned nothing', by); got.setdefault((s, c), []).append(r)
        if n == 1 and r != 'unread' and urllib.parse.urlsplit(u).path in ('', '/'): more += [(x, s, c) for x in choose(links(d, u, s), c, s, True) if robots(x)[0]][:2]
    write(work, [m for m in more if 'has' not in got[m[1:]]])
    print('in the browser:', dict(collections.Counter(max(r, key=RANK.index) for r in got.values())), flush=True)

if __name__ == '__main__': (second if sys.argv[1].isdigit() else first)(sys.argv[1], sys.argv[2], Path(sys.argv[3]))
