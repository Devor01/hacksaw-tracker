"""The only place where an answer is made. It looks at the saved copy, never at what anyone says about it.
python3 verify.py = prove every receipt again from its copy, and check that nothing was lost.
python3 verify.py again = after a rule change: judge every saved copy by the new rules. The old rows stay."""
import concurrent.futures as cf, json, subprocess, sys
from common import *

ONE, FAKE = "one game's page", 'le-made-up-game'  # some casinos build a page for any address, so a single page may prove nothing
NO = ('unread', '', 0, False)

def weigh(how, u, data, country, s):           # -> result, game, others, full list, page, one game's page only
    t = data.decode('utf-8', 'replace')
    if how in ('page', 'browser'):
        it = pieces(t)
        if closed(it) or how == 'browser' and elsewhere(t, s): return NO + (u, False)
        j = judge(u, it, country, s, fits(u, t, country, s)); return j[:4] + (u, j[4])
    if how == 'control': return ('invents' if any(FAKE in slug(x) for x in pieces(t) + heads(t)) else 'real'), FAKE, 0, False, u, False
    if how == 'agent page':                    # what the browser tool returned to an agent, from the fixed snippet
        j = json.loads(t); it = j['text'].split('|') + j['foot'].split('\n') + re.split(r'\s+[|–—·•-]\s+', j['title']) if 'text' in j else j['hacksaw'] + j['others'] + j['sample']
        if closed(it) or not (j.get('n') or j.get('lines')): return NO + (j['url'], False)
        g = judge(j['url'], it, country, s, fits(j['url'], t, country, s)); return g[:4] + (j['url'], g[4])
    L = t.split('\n') if how == 'page list' else [x['url'] for x in json.loads(t)]      # 'search': only the links, never the summary under them
    L = [l for l in L if l and on_site(l, s)]; fit = [l for l in L if not unfit(l, country, s)]
    got = {}
    for l in fit:
        g = title(last(l))
        if g and several(g): got.setdefault(g, l)
    named = [l for l in fit if 'hacksaw' in slug(urllib.parse.urlsplit(l).path)]
    others = len({o for o in (other(last(l)) for l in L) if o}); own = [g for g in got if slug(g) in OWN]
    if named or own or len(got) >= 2:
        g = (own or list(got) or ['Hacksaw page'])[0]; return 'lead', g, others, False, got.get(g) or named[0], False
    h = next((x for x in (hint(l) for l in L) if x), None)
    return ('hint' if h else 'none' if others >= 3 else 'nothing'), h or '', others, False, u, False

def remark(how, r, page, country, s, data=b'', one=False):
    if r == 'has' and one: return ONE
    if how == 'control': return 'asked for a made-up game'
    if r == 'unread': c = closed(pieces(data.decode('utf-8', 'replace'))).lower(); return 'the page says: ' + c if c else 'led to another site'
    return unfit(page, country, s) or ('the page does not show that it is for this country' if r == 'lead' and how in ('page', 'browser', 'agent page') else '')

def receipt(how, s, country, u, data, by, note=''):
    e = keep(data); r, g, n, full, page, one = weigh(how, u, kept(e), country, s)
    add('receipts.csv', [dict(checked_utc=now(), country=country, site=s, result=r, how=how, full_list='yes' if full else 'no', game=g, others=n, page_url=page, evidence=e, by=by, rules=RULES, note=note or remark(how, r, page, country, s, data, one))]); return r

def unread(how, s, country, u, why, by):
    add('receipts.csv', [dict(checked_utc=now(), country=country, site=s, result='unread', how=how, full_list='no', others=0, page_url=u, by=by, rules=RULES, note=why)]); return 'unread'

KEY = lambda r: (r['how'], r['page_url'], r['evidence'], r['country'], r['site'])

def proven(k):                                 # one receipt, worked out again from its copy
    how, u, e, c, s = k
    try: d = kept(e); w = weigh(how, u if how in ('page', 'browser', 'control') else 'https://%s/' % s, d, c, s); return w + (remark(how, w[0], w[4], c, s, d, w[5]),)
    except Exception as x: return ('error: %s' % x, '', 0, False, u, False, '')

def prove(R):                                  # four at a time: every copy is read again
    K = list({KEY(r) for r in R if r['evidence']})
    with cf.ProcessPoolExecutor(4) as ex: return dict(zip(K, ex.map(proven, K, chunksize=20)))

def check():
    bad = 0; R = rows('receipts.csv'); P = prove([r for r in R if r['rules'] == RULES])
    for i, r in enumerate(R, 2):
        if r['rules'] != RULES or not r['evidence']:
            if r['result'] in ('has', 'none') and not r['evidence']: bad += 1; print('line', i, 'has no saved copy')
            continue
        if P[KEY(r)][0] != r['result']: bad += 1; print('line', i, r['site'], 'says', r['result'], 'but its copy shows', P[KEY(r)][0])
    for f in ('sources.csv', 'listings.csv', 'receipts.csv'):
        old = subprocess.run(['git', 'show', 'HEAD:data/' + f], cwd=ROOT, capture_output=True, text=True).stdout.splitlines()
        lost = set(old) - set((DATA / f).read_text(encoding='utf-8').splitlines())
        if lost: bad += 1; print(f, 'lost or changed', len(lost), 'saved rows, for example:', sorted(lost)[0][:120])
    print('receipts:', len(R), '|', 'ALL GOOD' if not bad else '%d PROBLEMS' % bad); return bad

def again():                                   # the rules changed: judge every saved copy again, without visiting a site
    R = rows('receipts.csv'); k = lambda r: (r['checked_utc'], r['site'], r['country'], r['how'], r['evidence'], r['by']); done = {k(r) for r in R if r['rules'] == RULES}; todo = {}; new = []
    for r in R:
        if k(r) not in done: todo[k(r)] = r    # the newest judgement of the same reading
    P = prove(todo.values())
    for r in todo.values():
        q = dict(r, rules=RULES)
        if r['evidence']:
            w = P[KEY(r)]; q.update(result=w[0], game=w[1], others=w[2], full_list='yes' if w[3] else 'no', page_url=w[4], note=w[6])
            if w[0] != r['result']: print('  now %-8s was %-8s %-10s %s %s' % (w[0], r['result'], r['how'], r['site'], w[4][:80]))
        new.append(q)
    add('receipts.csv', new); print('judged again:', len(new))

if __name__ == '__main__':
    if sys.argv[1:] == ['again']: again()
    sys.exit(1 if check() else 0)
