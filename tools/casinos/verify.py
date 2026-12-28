"""The only place where an answer is made. It looks at the saved copy, never at what anyone says about it.
python3 verify.py = prove every receipt again from its copy, and check that nothing was lost.
python3 verify.py again = after a rule change: judge every saved copy by the new rules. The old rows stay."""
import json, subprocess, sys
from common import *

def weigh(how, u, data, country, s):           # -> result, game, others, full list, page
    t = data.decode('utf-8', 'replace')
    if how in ('page', 'browser'):
        it = pieces(t); c = closed(it); m = title(last(u))
        if m and slug(m) in OWN and any('-%s-' % slug(m) in '-%s-' % slug(h) for h in heads(t)): it.append(m)      # the game's own address, and the page's title names it
        return ('unread', '', 0, False, u) if c or how == 'browser' and elsewhere(t, s) else judge(u, it, country, s, fits(u, t, country, s)) + (u,)
    if how == 'agent page':                    # what the browser tool returned to an agent, from the fixed snippet
        j = json.loads(t); it = j['hacksaw'] + j['others'] + j['sample']
        return ('unread', '', 0, False, j['url']) if closed(it) or not j['lines'] else judge(j['url'], it, country, s, fits(j['url'], t, country, s)) + (j['url'],)
    L = t.split('\n') if how == 'page list' else [x['url'] for x in json.loads(t)]      # 'search': only the links, never the summary under them
    L = [l for l in L if l and on_site(l, s)]; fit = [l for l in L if not unfit(l, country, s)]
    got = {}
    for l in fit:
        g = title(last(l))
        if g and several(g): got.setdefault(g, l)
    named = [l for l in fit if 'hacksaw' in slug(urllib.parse.urlsplit(l).path)]
    others = len({o for o in (other(last(l)) for l in L) if o}); own = [g for g in got if slug(g) in OWN]
    if named or own or len(got) >= 2:
        g = (own or list(got) or ['Hacksaw page'])[0]; return 'lead', g, others, False, got.get(g) or named[0]
    h = next((x for x in (hint(l) for l in L) if x), None)
    return ('hint' if h else 'none' if others >= 3 else 'nothing'), h or '', others, False, u

def remark(how, r, page, country, s, data=b''):
    if r == 'unread': c = closed(pieces(data.decode('utf-8', 'replace'))).lower(); return 'the page says: ' + c if c else 'led to another site'
    return unfit(page, country, s) or ('the page does not show that it is for this country' if r == 'lead' and how in ('page', 'browser', 'agent page') else '')

def receipt(how, s, country, u, data, by, note=''):
    e = keep(data); r, g, n, full, page = weigh(how, u, kept(e), country, s)
    add('receipts.csv', [dict(checked_utc=now(), country=country, site=s, result=r, how=how, full_list='yes' if full else 'no', game=g, others=n, page_url=page, evidence=e, by=by, rules=RULES, note=note or remark(how, r, page, country, s, data))]); return r

def unread(how, s, country, u, why, by):
    add('receipts.csv', [dict(checked_utc=now(), country=country, site=s, result='unread', how=how, full_list='no', others=0, page_url=u, by=by, rules=RULES, note=why)]); return 'unread'

def check():
    bad = 0; R = rows('receipts.csv')
    for i, r in enumerate(R, 2):
        if r['rules'] != RULES or not r['evidence']:
            if r['result'] in ('has', 'none') and not r['evidence']: bad += 1; print('line', i, 'has no saved copy')
            continue
        try: w = weigh(r['how'], r['page_url'] if r['how'] in ('page', 'browser') else 'https://%s/' % r['site'], kept(r['evidence']), r['country'], r['site'])
        except Exception as x: bad += 1; print('line', i, r['site'], x); continue
        if w[0] != r['result']: bad += 1; print('line', i, r['site'], 'says', r['result'], 'but its copy shows', w[0])
    for f in ('sources.csv', 'listings.csv', 'receipts.csv'):
        old = subprocess.run(['git', 'show', 'HEAD:data/' + f], cwd=ROOT, capture_output=True, text=True).stdout.splitlines()
        lost = set(old) - set((DATA / f).read_text(encoding='utf-8').splitlines())
        if lost: bad += 1; print(f, 'lost or changed', len(lost), 'saved rows, for example:', sorted(lost)[0][:120])
    print('receipts:', len(R), '|', 'ALL GOOD' if not bad else '%d PROBLEMS' % bad); return bad

def again():                                   # the rules changed: judge every saved copy again, without visiting a site
    R = rows('receipts.csv'); k = lambda r: (r['checked_utc'], r['site'], r['country'], r['how'], r['evidence'], r['by']); done = {k(r) for r in R if r['rules'] == RULES}; new = []
    for r in R:
        if k(r) in done: continue
        done.add(k(r)); q = dict(r, rules=RULES)
        if r['evidence']:
            w = weigh(r['how'], r['page_url'] if r['how'] in ('page', 'browser') else 'https://%s/' % r['site'], kept(r['evidence']), r['country'], r['site'])
            q.update(result=w[0], game=w[1], others=w[2], full_list='yes' if w[3] else 'no', page_url=w[4], note=remark(r['how'], w[0], w[4], r['country'], r['site'], kept(r['evidence'])))
            if w[0] != r['result']: print('  now %-8s was %-8s %s %s' % (w[0], r['result'], r['site'], w[4][:80]))
        new.append(q)
    add('receipts.csv', new); print('judged again:', len(new))

if __name__ == '__main__':
    if sys.argv[1:] == ['again']: again()
    sys.exit(1 if check() else 0)
