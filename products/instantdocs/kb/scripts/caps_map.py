r"""Map Conga MERGEFIELDs (with \* Upper / \@ switches) to InstantDocs root/loop tags and report caps/format mismatches.
Usage: python caps_map.py conga.docx ids.docx"""
import sys, re, zipfile, html
sys.stdout.reconfigure(encoding='utf-8')
BS = '\\'


def conga_fields(p):
    x = zipfile.ZipFile(p).read('word/document.xml').decode('utf8')
    x = re.sub(r'<mc:Fallback>.*?</mc:Fallback>', '', x, flags=re.S)
    inst = ' '.join(html.unescape(i) for i in re.findall(r'<w:instrText[^>]*>([^<]*)</w:instrText>', x))
    inst += ' ' + ' '.join(html.unescape(i) for i in re.findall(r'w:instr="([^"]*)"', x))
    out = {}
    for m in re.finditer(r'MERGEFIELD\s+"?([A-Z0-9_:]+)"?', inst):
        name = m.group(1)
        tail = inst[m.end():m.end() + 80].split('MERGEFIELD')[0]
        up = (BS + '* Upper') in tail or (BS + '*Upper') in tail
        fmt = re.search(r'@\s*"([^"]*)"', tail)
        d = out.setdefault(name, {'upper': set(), 'fmt': set()})
        d['upper'].add(up)
        d['fmt'].add(fmt.group(1) if fmt else '')
    return out


def ids_tags(p):
    x = zipfile.ZipFile(p).read('word/document.xml').decode('utf8')
    x = re.sub(r'<mc:Fallback>.*?</mc:Fallback>', '', x, flags=re.S)
    res = {}
    for r in re.findall(r'<w:r[ >].*?</w:r>', x, flags=re.S):
        tt = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', r)))
        caps = bool(re.search(r'<w:caps(?: w:val="(?:1|true|on)")?/>', r))
        for tag in re.findall(r'\{([^{}#^/][^{}]*)\}', tt):
            base = tag.split('|')[0].strip()
            fmt = re.search(r"formatDate:'([^']*)'", tag)
            d = res.setdefault(base, {'caps': set(), 'fmt': set()})
            d['caps'].add(caps)
            d['fmt'].add(fmt.group(1) if fmt else '')
    return res


def norm(s):
    s = s.upper().replace('.', '_')
    s = re.sub(r'__(C|PC|R)(?=_|$)', '', s)
    return s.replace('__', '_')


C = conga_fields(sys.argv[1])
I = ids_tags(sys.argv[2])
prefix_map = {'OPPORTUNITY_': ['', 'Credit_Application__r.'], 'ACCOUNT_': ['Account.'],
              'CREDIT_FACILITY_': [''], 'CREDIT_APPLICATION_': ['Credit_Application__r.'],
              'CUSTOMER_': ['Customer__r.'], 'GUARANTOR_CO_APPLICANT_': ['']}
Inorm = {}
for t in I:
    Inorm.setdefault(norm(t), []).append(t)
for cname, cd in sorted(C.items()):
    pre = next((p for p in prefix_map if cname.startswith(p)), None)
    if not pre:
        continue
    rest = cname[len(pre):]
    cands = set()
    for ip in prefix_map[pre]:
        cands.update(Inorm.get(norm(ip) + rest if ip else rest, []))
    cu = True in cd['upper']
    if not cands:
        print(f'NOTAG  {cname:58} conga={"UPPER" if cu else "-"} fmt={sorted(f for f in cd["fmt"] if f)}')
        continue
    for t in sorted(cands):
        ic = I[t]['caps']
        msg = []
        if cu and False in ic:
            msg.append('NEEDS CAPS' + (' (some runs)' if True in ic else ''))
        if not cu and True in ic:
            msg.append('has caps, Conga not' + (' (some runs)' if False in ic else ''))
        cf = sorted(f for f in cd['fmt'] if f)
        f2 = sorted(f for f in I[t]['fmt'] if f)
        if f2 or cf:
            msg.append(f'fmt conga={cf} ids={f2}')
        print(f'{"FIX " if msg else "ok  "}   {cname:58} -> {t:50} {"; ".join(msg)}')
