"""Shared pieces: names, saved page copies, and what a page shows. Only Python's standard library."""
import csv, fcntl, gzip, hashlib, html, os, re, threading, time
import urllib.error, urllib.parse, urllib.request, urllib.robotparser
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATA, EVID = ROOT / 'data', ROOT / 'evidence'
UA = 'hacksaw-tracker/1.0 (personal market research)'
RULES = '5'                                    # raise this when a rule changes: older receipts then stop counting
RECEIPT = 'checked_utc,country,site,result,how,full_list,game,others,page_url,evidence,by,rules,note'.split(',')
LOCK, RLOCK, ROBOTS = threading.Lock(), threading.Lock(), {}

def now(): return time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())

# ---- files ----
def rows(name):
    f = DATA / name
    if not f.exists(): return []
    with open(f, newline='', encoding='utf-8') as h: return list(csv.DictReader(h))

def add(name, new):                            # only ever adds rows
    with LOCK, open(DATA / name, 'a+', newline='', encoding='utf-8') as h:
        fcntl.flock(h, fcntl.LOCK_EX); h.seek(0); head = next(csv.reader(h), None)      # another run may be adding rows too
        if not head: head = RECEIPT; h.write(','.join(head) + '\n')
        h.seek(0, 2); w = csv.DictWriter(h, head, lineterminator='\n')
        for r in new: w.writerow({k: re.sub(r'\s+', ' ', str(r.get(k, ''))).strip() for k in head})

def keep(data):                                # saves a copy under its own fingerprint
    s = hashlib.sha256(data).hexdigest(); p = EVID / s[:2] / (s + '.gz')
    if not p.exists():
        p.parent.mkdir(parents=True, exist_ok=True); t = p.with_suffix('.%d' % threading.get_ident())
        t.write_bytes(gzip.compress(data, 9, mtime=0)); os.replace(t, p)
    return s

def kept(s):
    d = gzip.decompress((EVID / s[:2] / (s + '.gz')).read_bytes())
    if hashlib.sha256(d).hexdigest() != s: raise ValueError('this copy was changed: ' + s)
    return d

# ---- names ----
def site(u):
    h = urllib.parse.urlsplit(u if '//' in u else '//' + u).netloc.lower().split('@')[-1].split(':')[0].strip('.')
    return re.sub(r'^www\d?\.', '', h)

def on_site(u, s): h = site(u); return h == s or h.endswith('.' + s)
def last(u): return ([p for p in urllib.parse.urlsplit(u).path.split('/') if p] or [''])[-1]

def slug(x):
    x = html.unescape(urllib.parse.unquote(str(x))).lower().replace("'", '').replace('’', '').replace('‘', '')
    x = re.sub(r'\.(html?|php|aspx)$', '', re.sub(r'_blt[0-9a-f]+/?$', '', x))
    return re.sub(r'(?:(?<=-)|^)and-', '', re.sub(r'[^a-z0-9]+', '-', x).strip('-'))

GAMES = {slug(r['game']): r['game'] for r in rows('games.csv')}
TAIL = re.compile(r'-(?:image|logo|icon|thumb|thumbnail|slots?|online|game|hold-win|hacksaw-gaming|hacksaw|spielautomat|spilleautomat|spillemaskine|tragaperras|mobile|desktop|vrx|[89]\d|\d{3,})$')
HEAD = re.compile(r'^(?:play-now|play|spil|spiel|jugar|hacksaw-gaming|hacksaw|image-of)-')
# Names no other studio uses. Any other single name counts only when the page also names Hacksaw.
OWN = {slug(x) for x in '''Wanted Dead or a Wild|Le Bandit|Le Pharaoh|Le King|Le Zeus|Le Viking|Le Cowboy|Le Fisherman|Chaos Crew|Chaos Crew 2|Chaos Crew 3|Hand of Anubis|RIP City|Duel at Dawn|Ze Zeus|Dork Unit|Gladiator Legends|Toshi Video Club|Pray for Three|Benny the Beer|Donny Dough|Donut Division|Slayers Inc|Bullets and Bounty|2 Wild 2 Die|Marlin Masters'''.split('|')}
NOT_OURS = ('blazin-hot-7s-stack-em-up',)      # looks like Hacksaw's Stack 'Em, but isn't
OTHER_GAMES = {slug(x) for x in '''Starburst|Book of Dead|Sweet Bonanza|Gates of Olympus|Big Bass Bonanza|Big Bass Splash|Gonzo's Quest|Reactoonz|Legacy of Dead|Fire Joker|Rainbow Riches|Bonanza Megaways|Fishin' Frenzy|Book of Ra|Book of Ra Deluxe|Eye of Horus|Sugar Rush|The Dog House|Wolf Gold|Dead or Alive 2|Twin Spin|Immortal Romance|Thunderstruck II|Mega Moolah|Money Train 4|Razor Shark|Jammin' Jars|San Quentin|Mental|Buffalo King|Cleopatra|Wolf Run|Divine Fortune|Blood Suckers|Moon Princess|Rise of Olympus|Ramses Book|Extra Chilli|Age of the Gods|9 Masks of Fire|Floating Dragon|Fruit Party|Blazin Hot 7s Stack Em Up|Pirots|Pirots 4'''.split('|')}
OTHER_STUDIOS = {slug(x) for x in '''NetEnt|Play'n GO|Play n GO|Pragmatic Play|Red Tiger|Red Tiger Gaming|Nolimit City|Big Time Gaming|Blueprint|Blueprint Gaming|Relax Gaming|ELK Studios|ELK|Push Gaming|Thunderkick|Quickspin|Yggdrasil|Microgaming|Games Global|Greentube|Novoline|Merkur|Gamomat|IGT|Light & Wonder|Wazdan|Playson|Spinomenal|Evolution|Inspired|Playtech|Betsoft|iSoftBet|Stakelogic|Endorphina|BGaming|Kalamba|Booming Games|Hölle Games|Swintt|Peter & Sons|3 Oaks|Skywind|Ainsworth|Everi|Aristocrat|Bragg|Oryx|Bally Wulff|Scientific Games|SG Digital|Eyecon|Gaming Realms|Slingo|Novomatic|Print Studios|Avatarux|Fantasma|Realistic Games|Iron Dog'''.split('|')}

def cut(s, known):                             # trims words such as "slot" or "play" until the name is known, or gives up
    for _ in range(5):
        if s in known: return s
        t = TAIL.sub('', s)
        if t == s: t = HEAD.sub('', s)
        if t == s: return None
        s = t

def title(x): s = cut(slug(x), GAMES); return GAMES[s] if s else None
def several(g): return '-' in slug(g)          # a name of more than one word
def other(x): s = slug(x); return cut(s, OTHER_STUDIOS) or cut(s, OTHER_GAMES)
LOOSE = [s for s in GAMES if '-' in s and (len(s) >= 8 or s in OWN)]

def hint(x):                                   # anything that looks like Hacksaw. Never proof, but it blocks "not there"
    s = '-' + slug(x) + '-'
    for n in NOT_OURS: s = s.replace(n, '')
    return 'Hacksaw' if 'hacksaw' in s else next((GAMES[g] for g in LOOSE if '-' + g + '-' in s), None)

# ---- what a page shows ----
WRONG_PAGE = re.compile(r'(?i)/(blog|news|noticias|nyheder|reviews?|slot-reviews|free-slots|free-games|demos?|guides?|artikel|magazin|ratgeber|promo\w*|help|terms|tag|author)(/|$)')
LANG = {'UK': 'en uk gb en-gb', 'DK': 'da dk en da-dk en-dk', 'DE': 'de en de-de en-de', 'ES': 'es en ca es-es', 'ON': 'en fr on en-on ca-on'}      # Ontario: /en-ca/ is all of Canada
EXCEPT = {(r['site'], r['country']): r['why'] for r in rows('exceptions.csv')}

def unfit(u, country, s):                      # why a page can never prove anything for this site and country
    if not on_site(u, s): return 'not on the licensed site'
    p = urllib.parse.urlsplit(u).path
    if WRONG_PAGE.search(p): return 'blog, review, demo or promotion'
    m = re.match(r'/([a-z]{2}(?:-[a-z]{2})?)(/|$)', p.lower())
    if m and country in LANG and m[1] not in LANG[country].split(): return 'page for another country'
    return EXCEPT.get((s, country)) or EXCEPT.get((s, '*')) or ''

LISTS = re.compile(r'(?i)/(?:game-|slot-|casino-)?(providers?|software|studios?|hersteller|anbieter|spielehersteller|proveedores|leverandoerer|spiludviklere|spiludbydere|a-?to?-?z|all-games|all-slots|alle-spiele|alle-slots)/?$')
LOBBY = re.compile(r'(?i)/(online-|video-|casino-|slot-)?(slots?|slot-games|casino|casino-games|games|spilleautomater|spilleautomat|tragaperras|spielautomaten|automatenspiele|spiele|juegos)(-online)?/?$')
STUDIO = re.compile(r'(?:checkbox-)?hacksaw(?:-gaming)?(?:-(?:unchecked|checked|logo|image|icon|slots?|games?|\d+))*')      # Hacksaw as an entry of its own in a list or filter

# Is this page that country's version of the site? One .com address often serves many countries, and shows each its own games.
ENDING = {'UK': '.uk', 'DK': '.dk', 'DE': '.de', 'ES': '.es'}      # not Ontario: .ca is all of Canada
PLACE = {'UK': 'uk|gb|en-gb', 'DK': 'dk|da-dk', 'DE': 'de-de', 'ES': 'es-es', 'ON': 'on|ontario|ca-on|en-on'}
REGULATOR = {'UK': r'gambling\s*commission(?!er)', 'DK': r'spillemyndighed', 'DE': r'gl(?:ü|ue|&uuml;|\\u00fc)cksspiel-?(?:beh|aufs)', 'ES': r'ordenaci(?:ó|o|&oacute;|\\u00f3)n\s*del\s*juego|ordenacionjuego|\bdgoj\b', 'ON': r'igaming\s*ontario|\bagco\b|gaming commission of ontario'}
ABROAD = re.compile(r'(?i)malta gaming authority|\bmga/|cura(?:ç|c|&ccedil;|\\u00e7)ao|kahnawake|anjouan|spelinspektionen')

def shared():                                  # sites licensed in two or more countries: naming a regulator says nothing there
    k = {s['source']: s['country'] for s in rows('sources.csv') if s['kind'] == 'licensed'}; d = {}
    for r in rows('listings.csv'):
        if r['source'] in k: d.setdefault(r['site'], set()).add(k[r['source']])
    return {s for s, c in d.items() if len(c) > 1}
SHARED = shared()

def fits(u, page, country, s):
    b = urllib.parse.urlsplit(u); p = PLACE.get(country, '-'); first = (b.path.lower().split('/') + ['', ''])[1]
    if re.fullmatch(p, first) or re.search(r'(?:^|\.)(?:%s)\.' % p, b.netloc.lower()) or (country in ENDING and s.endswith(ENDING[country])): return True
    return s not in SHARED and country in REGULATOR and bool(re.search('(?i)' + REGULATOR[country], page)) and not ABROAD.search(page)

def elsewhere(page, s):                        # a browser hides redirects: does the page itself say it belongs to another site?
    m = next((x for x in re.findall(r'(?is)<link\b[^>]*>', page) if re.search(r'(?i)rel\s*=\s*["\']?canonical', x)), '') or next(iter(re.findall(r'(?is)<meta\b[^>]*og:url[^>]*>', page)), '')
    m = re.search(r'https?://[^"\'\s>]+', m); return bool(m) and not on_site(m[0], s)

def heads(page): return [re.sub(r'<[^>]+>', ' ', x) for x in re.findall(r'(?is)<(?:title|h1)[^>]*>(.*?)</(?:title|h1)>', page) + re.findall(r'(?i)property="og:title"\s+content="([^"]+)"', page)]

def pieces(page):                              # every separate piece of visible text, and the names of pictures and buttons
    p = re.sub(r'(?is)<(script|style|noscript|template)\b[^>]*>.*?</\1>', ' ', page)
    a = re.findall(r'(?is)\s(?:alt|title|aria-label)\s*=\s*"([^"<>]{2,120})"', p)
    for x in heads(p): a += re.split(r'\s+[|–—·•-]\s+|:\s', x)
    return [t for t in (re.sub(r'\s+', ' ', html.unescape(x)).strip() for x in re.split(r'<[^>]+>', p) + a) if t]

def judge(u, items, country, s, here=True):    # -> result, game, other names seen, full list of studios?, only one game's page?   here: is the page for this country?
    items = list(dict.fromkeys(items)); named = any('hacksaw' in slug(x) for x in items)
    seen = {g for g in map(title, items) if g}; many = sorted((g for g in seen if several(g)), key=lambda g: (slug(g) not in OWN, g))
    others = {o for o in map(other, items) if o}; full = here and bool(LISTS.search(urllib.parse.urlsplit(u).path)) and len({o for o in others if o in OTHER_STUDIOS}) >= 8
    mine = title(last(u))
    if not unfit(u, country, s):
        g = mine if mine in seen and (named or slug(mine or '') in OWN) else None; own = sorted(g for g in seen if slug(g) in OWN); path = urllib.parse.urlsplit(u).path; shop = bool(LISTS.search(path) or LOBBY.search(path))
        lots = len(many) >= 3 and (named or bool(own)) or shop and bool(own)      # on a list of games, one name only Hacksaw uses is enough
        if g or lots: return 'has' if here else 'lead', g or (own or many)[0], len(others), full, not lots
        if here and (shop or path in ('', '/')) and (own or any(STUDIO.fullmatch(slug(x)) for x in items)): return 'lead', own[0] if own else 'Hacksaw', len(others), full, False
    h = (many or [None])[0] or ('Hacksaw' if named else None) or next((x for x in map(hint, items + [last(u)]) if x), None)
    if h: return 'hint', h, len(others), full, False
    return ('none' if len(others) >= 5 else 'nothing'), '', len(others), full, False

CLOSED = re.compile(r"(?i)just a moment|verify you are human|are you a robot|access denied|attention required|available (?:in|from) your (?:region|country|location)|restricted (?:country|region|territory)|nicht in ihrem land|no disponible en tu|is unavailable we.ll be back")
def closed(items): t = ' '.join(items); m = CLOSED.search(t) if len(t) < 3000 else None; return m[0] if m else ''

# ---- reading ----
def reason(e):                                 # why a site didn't answer, in words
    t = str(getattr(e, 'reason', e)).lower()
    for w, x in ((r'nodename|not known|name resolution', 'no such address'), (r'timed? ?out', 'no answer in time'), (r'certificate|ssl', 'certificate problem'), (r'refused|reset|closed', 'connection closed')):
        if re.search(w, t): return x
    return type(e).__name__

def get(u, cap=6_000_000, wait=12):
    end = time.time() + 2 * wait
    try:
        q = urllib.request.Request(urllib.parse.quote(u, safe=":/?#[]@!$&'()*+,;=%~"), headers={'User-Agent': UA, 'Accept-Encoding': 'gzip'})
        with urllib.request.urlopen(q, timeout=wait) as r:
            d = b''
            while len(d) < cap:
                x = r.read(65536); d += x
                if not x: break
                if time.time() > end: return 'too slow', b'', u
            if d[:2] == b'\x1f\x8b':
                try: d = gzip.decompress(d)
                except Exception: pass
            return r.status, d, r.geturl()
    except urllib.error.HTTPError as e: return e.code, b'', u
    except Exception as e: return reason(e), b'', u

OFF = {r['site'] for r in rows('off_limits.csv')}

def robots(u):                                 # -> may it be opened by script, why not, the text of robots.txt
    if any(on_site(u, s) for s in OFF): return False, 'off limits: see off_limits.csv', ''
    b = urllib.parse.urlsplit(u); k = b.scheme + '://' + b.netloc
    with RLOCK: r = ROBOTS.get(k)
    if not r:
        st, d, _ = get(k + '/robots.txt', 500_000); t = d.decode('utf-8', 'replace'); p = None
        if st == 200 and '<html' not in t[:600].lower(): p = urllib.robotparser.RobotFileParser(); p.parse(t.splitlines())
        r = (p, '', t if p else '') if st in (200, 404, 410) else (False, 'robots.txt could not be read: %s' % st, '')
        with RLOCK: ROBOTS[k] = r
    if r[0] is False: return False, r[1], ''
    return (not r[0] or r[0].can_fetch(UA, u)), '' if not r[0] or r[0].can_fetch(UA, u) else 'robots.txt forbids it', r[2]
