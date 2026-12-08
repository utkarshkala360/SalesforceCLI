r"""Build x360dc__Object_Query__c for an InstantDocs template from ALL its tags (plain tags, conditions, ternaries),
resolved against org describes with exact API-name case.  Root = base object; child loops (one level) become
sub-queries.  X360ID.* data-set tags are ignored (they come from Apex).
Usage: python make_query.py template.docx BaseObject schema_dir [existing_query_json] > query.soql"""
import sys, re, zipfile, html, json, os
sys.stdout.reconfigure(encoding='utf-8')
path, base, sdir = sys.argv[1:4]
existing = sys.argv[4] if len(sys.argv) > 4 else None
cache = {}


def desc(obj):
    if obj not in cache:
        f = os.path.join(sdir, obj + '.json')
        cache[obj] = json.load(open(f, encoding='utf-8-sig'))['result'] if os.path.exists(f) else None
    return cache[obj]


def canon(obj, dotted):
    parts = dotted.split('.')
    cur, out = obj, []
    for i, p in enumerate(parts):
        d = desc(cur)
        if d is None:
            return None
        if i == len(parts) - 1:
            f = [x['name'] for x in d['fields'] if x['name'].lower() == p.lower()]
            return '.'.join(out + [f[0]]) if f else None
        r = [(x['relationshipName'], x['referenceTo']) for x in d['fields']
             if x.get('relationshipName') and x['relationshipName'].lower() == p.lower()]
        if not r:
            return None
        out.append(r[0][0])
        cur = r[0][1][0]
    return None


def child(obj, rel):
    for c in desc(obj)['childRelationships']:
        if c.get('relationshipName') == rel:
            return c['childSObject']
    return None


z = zipfile.ZipFile(path)
fields = {None: [], }
order = [None]
for part in ['word/document.xml'] + sorted(n for n in z.namelist() if re.match(r'word/(header|footer)\d*\.xml$', n)):
    t = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', z.read(part).decode('utf8'))))
    stack = [(None, base)]          # (relationship name or None for root, object) ; 'X' for X360ID rows
    for m in re.finditer(r'\{([#^/]?)([^{}]*)\}', t):
        op, body = m.group(1), m.group(2).strip()
        if op == '/':
            if len(stack) > 1:
                stack.pop()
            continue
        rel, obj = stack[-1]
        expr = body.split('|')[0].strip()
        if op and op in '#^':
            if expr.startswith('X360ID.'):
                stack.append(('X', 'X'))
                continue
            if obj != 'X' and re.fullmatch(r'[A-Za-z0-9_]+', expr) and child(obj, expr):
                stack.append((expr, child(obj, expr)))
                if expr not in fields:
                    fields[expr] = []
                    order.append(expr)
                continue
            stack.append((rel, obj))
        if obj == 'X':
            continue
        for ident in re.findall(r'(?<![\'"\w.])([A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)*)(?![\'"\w(])', expr):
            if ident in ('true', 'false', 'null'):
                continue
            # scope chain: innermost loop object first, then outer ones
            for srel, sobj in reversed(stack):
                if sobj == 'X':
                    continue
                c = canon(sobj, ident)
                if c:
                    if c not in fields[srel]:
                        fields[srel].append(c)
                    break
            else:
                print(f'-- WARNING unresolved: {ident} in {{{body}}}', file=sys.stderr)
if existing:
    q = json.load(open(existing, encoding='utf-8'))['result']['records'][0]['x360dc__Object_Query__c']
    head = q.split('(SELECT')[0]
    for f in re.findall(r'[A-Za-z_][\w.]*', head.replace('SELECT', '').split('FROM')[0]):
        c = canon(base, f)
        if c and c not in fields[None]:
            fields[None].append(c)
            print(f'-- kept from existing query: {c}', file=sys.stderr)
lines = ['SELECT ' + ',\n  '.join(fields[None])]
for rel in order[1:]:
    lines.append(f'  (SELECT {", ".join(fields[rel]) or "Id"} FROM {rel})')
print(',\n'.join(lines) + f'\nFROM {base}')
