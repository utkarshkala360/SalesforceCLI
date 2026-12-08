"""Check every non-X360ID tag of an InstantDocs template against org describes (exact case), resolving loop context.
Usage: python validate_tags.py template.docx BaseObject schema_dir
Describes are cached as <schema_dir>/<Object>.json; missing ones are fetched with the sf CLI from the org in IDOCS_ORG."""
import sys, re, zipfile, html, json, os, subprocess
sys.stdout.reconfigure(encoding='utf-8')
path, base, sdir = sys.argv[1:4]
ORG = os.environ.get('IDOCS_ORG', '')
SF = os.path.join(os.environ.get('APPDATA', ''), 'npm', 'sf.cmd') if os.name == 'nt' else 'sf'
cache = {}
MISSING = set()
def desc(obj):
    if obj not in cache:
        f = os.path.join(sdir, obj + '.json')
        if not os.path.exists(f) and ORG:
            os.makedirs(sdir, exist_ok=True)
            r = subprocess.run([SF, 'sobject', 'describe', '-s', obj, '-o', ORG, '--json'], capture_output=True, text=True, encoding='utf-8')
            if r.returncode == 0:
                open(f, 'w', encoding='utf-8').write(r.stdout)
        try: cache[obj] = json.load(open(f, encoding='utf-8-sig'))['result']
        except Exception: cache[obj] = None
    return cache[obj]
def resolve(obj, dotted):
    """returns (ok, message, canonical)"""
    parts = dotted.split('.'); cur = obj; canon = []
    for i, p in enumerate(parts):
        d = desc(cur)
        if d is None: return False, f'no describe for {cur}', None
        last = i == len(parts) - 1
        if last:
            exact = [f['name'] for f in d['fields'] if f['name'] == p]
            if exact: canon.append(p); return True, '', '.'.join(canon)
            ci = [f['name'] for f in d['fields'] if f['name'].lower() == p.lower()]
            if ci: return False, f'CASE: {p} should be {ci[0]}', '.'.join(canon + [ci[0]])
            return False, f'MISSING field {p} on {cur}', None
        rels = [(f['relationshipName'], f['referenceTo']) for f in d['fields'] if f.get('relationshipName')]
        ex = [r for r in rels if r[0] == p]
        ci = [r for r in rels if r[0] and r[0].lower() == p.lower()]
        if not ex and ci: return False, f'CASE: relationship {p} should be {ci[0][0]}', None
        if not ex: return False, f'MISSING relationship {p} on {cur}', None
        canon.append(p); cur = ex[0][1][0]
    return True, '', '.'.join(canon)
def child_obj(obj, rel):
    d = desc(obj)
    for c in d['childRelationships']:
        if c.get('relationshipName') == rel: return c['childSObject']
    for c in d['childRelationships']:
        if c.get('relationshipName') and c['relationshipName'].lower() == rel.lower(): return 'CASE:' + c['relationshipName']
    return None
z = zipfile.ZipFile(path)
probs = {}
for part in ['word/document.xml'] + sorted(n for n in z.namelist() if re.match(r'word/(header|footer)\d*\.xml$', n)):
    t = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', z.read(part).decode('utf8'))))
    stack = [base]   # object context stack; 'X' = X360ID row; conditions push same object
    for m in re.finditer(r'\{([#^/]?)([^{}]*)\}', t):
        op, body = m.group(1), m.group(2).strip()
        if op == '/':
            if len(stack) > 1: stack.pop()
            continue
        ctx = stack[-1]
        expr = body.split('|')[0].strip()
        if op and op in '#^':
            if expr.startswith('X360ID.'): stack.append('X'); continue
            if ctx != 'X' and re.fullmatch(r'[A-Za-z0-9_]+__r|[A-Za-z]+s', expr) and child_obj(ctx, expr):
                c = child_obj(ctx, expr)
                if c.startswith('CASE:'): probs.setdefault(f'{ctx}: loop {expr} should be {c[5:]}', 0); stack.append('X')
                else: stack.append(c)
                continue
            stack.append(ctx)
        if ctx == 'X': continue
        for ident in re.findall(r'(?<![\'"\w.])([A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)*)(?![\'"\w(])', expr):
            if ident in ('true', 'false', 'null') or ident.startswith('X360ID'): continue
            res = [resolve(c, ident) for c in reversed(stack) if c != 'X']   # scope chain: inner -> outer
            if any(r[0] for r in res): continue
            ok, msg, _ = next((r for r in res if r[1].startswith('CASE')), res[0])
            if not ok: probs[f'{ctx}: {{{body}}} -> {msg}'] = probs.get(f'{ctx}: {{{body}}} -> {msg}', 0) + 1
for k, v in sorted(probs.items()): print(f'{v:3}x  {k}')
print(f'== {len(probs)} distinct problems; describes missing: {sorted(MISSING)}')
