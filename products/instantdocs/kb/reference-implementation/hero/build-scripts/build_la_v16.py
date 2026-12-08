r"""eSign Loan Agreement v16 = v15 (active 068Bg00000F1UjPIAV) + Dhruv's instructions of 2026-11-29:
K15 KFS "Phone number and email id of the nodal grievance redressal officer": same details as the Manual agreement,
    with "Mr." instead of "Ms.":  Ms. [grievance officer] -> Mr. [nodal officer] ; <phone> -> <phone>
    (address, e-mail and hours are already identical).
K16 Schedule III Disbursement Request Form and Schedule IV End Use Declaration, "To," address -> Registered Office
    (reverts v14 K11 DLF Downtown):
        Hero FinCorp Limited / 34, Community Centre, / Basant Lok, Vasant Vihar, / New Delhi-110057
Usage: python build_la_v16.py <v15.docx> <v16.docx>"""
import sys, re, zipfile, html
from lxml import etree
sys.stdout.reconfigure(encoding='utf-8')
SRC, DST = sys.argv[1], sys.argv[2]
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
q = lambda t: '{%s}%s' % (W, t)
XS = '{http://www.w3.org/XML/1998/namespace}space'
zin = zipfile.ZipFile(SRC)
root = etree.fromstring(zin.read('word/document.xml'))
txt = lambda e: ''.join(t.text or '' for t in e.iter(q('t')))
log = []


def replace_in_para(p, old, new):
    """replace text that may be split across runs; result goes into the first run that holds part of it"""
    ts = [t for t in p.iter(q('t'))]
    full = ''.join(t.text or '' for t in ts)
    i = full.find(old)
    assert i >= 0, (old, full)
    pos = 0
    done = False
    for t in ts:
        s = t.text or ''
        a, b = pos, pos + len(s)
        pos = b
        if b <= i or a >= i + len(old):
            continue
        lo, hi = max(i, a) - a, min(i + len(old), b) - a
        t.text = s[:lo] + ('' if done else new) + s[hi:]
        t.set(XS, 'preserve')
        done = True


def set_lines(p, lines):
    """paragraph text -> lines separated by w:br, keeping the first run's formatting"""
    runs = [r for r in p.findall(q('r')) if r.find(q('t')) is not None]
    first = runs[0]
    for r in p.findall(q('r'))[1:] if False else [r for r in p.findall(q('r')) if r is not first]:
        p.remove(r)
    for ch in list(first):
        if etree.QName(ch).localname != 'rPr':
            first.remove(ch)
    for k, line in enumerate(lines):
        if k:
            etree.SubElement(first, q('br'))
        t = etree.SubElement(first, q('t')); t.text = line; t.set(XS, 'preserve')


ps = list(root.iter(q('p')))
# ---- K15 ----
pn = [p for p in ps if '[grievance officer]' in txt(p)]
assert len(pn) == 1, len(pn)
replace_in_para(pn[0], 'Ms. [grievance officer]', 'Mr. [nodal officer]')
pc = [p for p in ps if '<phone>' in txt(p)]
assert len(pc) == 1, len(pc)
replace_in_para(pc[0], '<phone>', '<phone>')
log.append('K15 nodal officer -> Mr. [nodal officer], <phone>')

# ---- K16 Schedule III (3 lines after "To,") ----
i3 = [i for i, p in enumerate(ps) if txt(p) == 'Hero FinCorp Limited 2nd Floor, Tower 3, DLF Downtown, DLF City,']
assert len(i3) == 1 and txt(ps[i3[0] - 1]).strip() == 'To,'
p = ps[i3[0]]
replace_in_para(p, '2nd Floor, Tower 3, DLF Downtown, DLF City,', '34, Community Centre,')
assert txt(ps[i3[0] + 1]) == 'Phase 3 Road, Sector 25A,' and txt(ps[i3[0] + 2]) == 'Gurugram, Haryana – 122002'
for pp, s in ((ps[i3[0] + 1], 'Basant Lok, Vasant Vihar,'), (ps[i3[0] + 2], 'New Delhi-110057')):
    ts = list(pp.iter(q('t'))); ts[0].text = s; ts[0].set(XS, 'preserve')
    for t in ts[1:]:
        t.text = ''
log.append('K16 Schedule III Disbursement Request Form address -> 34, Community Centre / Basant Lok, Vasant Vihar / New Delhi-110057')

# ---- K16 Schedule IV (one paragraph after "Hero FinCorp Limited") ----
DLF = '2nd Floor, Tower 3, DLF Downtown, DLF City, Phase 3 Road, Sector 25A, Gurugram, Haryana – 122002'
i4 = [i for i, p in enumerate(ps) if txt(p) == DLF and txt(ps[i - 1]).strip() == 'Hero FinCorp Limited']
assert len(i4) == 1, len(i4)
assert any('END USE DECLARATION' in txt(ps[k]) for k in range(i4[0] - 15, i4[0]))
set_lines(ps[i4[0]], ['34, Community Centre,', 'Basant Lok, Vasant Vihar,', 'New Delhi-110057'])
ind = ps[i4[0]].find(q('pPr') + '/' + q('ind'))
assert ind is not None and ind.get(q('right')) == '8573', None if ind is None else ind.get(q('right'))
ind.set(q('right'), '5000')   # the 15 cm right indent wrapped the old one-line address; 4 explicit lines need more width
log.append('K16 Schedule IV End Use Declaration address -> same 3 lines')

xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
vis = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', xml.decode('utf8'))))
o, inv, cl = (len(re.findall(p, vis)) for p in (r'\{#', r'\{\^', r'\{/'))
assert o + inv == cl
assert '[grievance officer]' not in vis and '<phone>' not in vis and vis.count('Mr. [nodal officer]') == 1
assert vis.count('Community Centre') == 4, vis.count('Community Centre')   # parties clause, back cover, Sch III, Sch IV
assert vis.count('DLF Downtown') == 2, vis.count('DLF Downtown')           # KFS Branch Address + back-cover Corporate Office
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print('\n'.join(log)); print('written', DST)
