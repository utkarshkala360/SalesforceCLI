"""v14 = v13 + Hero observations 9 and 12.
K10 (obs 9, "Layout has to be corrected", KFS 5. Details of the Co-Borrower/s): each of the 5 boxes had a blank line,
    an NA paragraph with 50 pt space-before, and another blank line ABOVE the details, so a filled box pushed its
    details ~75 pt down.  Now: blank lines removed; the vertical gap lives INSIDE the NA condition as line breaks
    ({^X360ID.coBorrowerK} + 5 breaks + NA{/X360ID.coBorrowerK}) -> empty box = NA centred (Conga), filled box =
    details from the top (Conga).
K11 (obs 12, "Address to be updated as mentioned above"): Hero's letters addressed TO Hero (Schedule III Disbursement
    Request Form and Schedule IV) now use the DLF Downtown address (Branch/Corporate).  Registered Office mentions
    (parties clause, back cover) stay at 34, Community Centre as in Conga.
Usage: python build_la_v14.py <v13.docx> <v14.docx>"""
import sys, re, zipfile, html, copy
from lxml import etree
sys.stdout.reconfigure(encoding='utf-8')
SRC, DST = sys.argv[1], sys.argv[2]
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
q = lambda t: '{%s}%s' % (W, t)
zin = zipfile.ZipFile(SRC)
root = etree.fromstring(zin.read('word/document.xml'))
txt = lambda e: ''.join(t.text or '' for t in e.iter(q('t')))
log = []

# ---------- K10 co-borrower boxes ----------
rows = [tr for tr in root.iter(q('tr')) if 'X360ID.coBorrower' in txt(tr)]
assert len(rows) == 5, len(rows)
for k, tr in enumerate(rows):
    tc = tr.findall(q('tc'))
    assert len(tc) == 1
    ps = tc[0].findall(q('p'))
    na = '{^X360ID.coBorrower%d}NA{/X360ID.coBorrower%d}' % (k, k)
    assert txt(ps[0]).strip() == '' and txt(ps[1]) == na and txt(ps[2]) == '' and txt(ps[3]).startswith('{#X360ID.coBorrower%d}' % k), (k, [txt(p) for p in ps[:4]])
    for p in (ps[0], ps[2]):
        assert p.find('.//' + q('drawing')) is None
        tc[0].remove(p)
    p = ps[1]
    sp = p.find(q('pPr') + '/' + q('spacing'))
    if sp is not None and sp.get(q('before')): del sp.attrib[q('before')]
    runs = [r for r in p.findall(q('r')) if r.find(q('t')) is not None]
    assert len(runs) == 1 and runs[0].findtext(q('t')) == na, (k, [r.findtext(q('t')) for r in runs])
    r0 = runs[0]
    r0.find(q('t')).text = '{^X360ID.coBorrower%d}' % k
    idx = list(p).index(r0)
    new = []
    for _ in range(5):
        rb = copy.deepcopy(r0); rb.remove(rb.find(q('t'))); etree.SubElement(rb, q('br')); new.append(rb)
    rn = copy.deepcopy(r0); rn.find(q('t')).text = 'NA{/X360ID.coBorrower%d}' % k; new.append(rn)
    for j, el in enumerate(new): p.insert(idx + 1 + j, el)
log.append('K10 KFS co-borrower boxes: 5 boxes restructured (2 blank lines removed each, 50 pt gap moved inside the NA condition)')

# ---------- K11 letters addressed to Hero ----------
DLF1, DLF2, DLF3 = '2nd Floor, Tower 3, DLF Downtown, DLF City,', 'Phase 3 Road, Sector 25A,', 'Gurugram, Haryana – 122002'
def set_text(p, s):
    ts = [t for t in p.iter(q('t'))]
    ts[0].text = s; ts[0].set('{http://www.w3.org/XML/1998/namespace}space', 'preserve')
    for t in ts[1:]: t.text = ''
ps = list(root.iter(q('p')))
# Schedule III: 'Hero FinCorp Limited ' + br + '34, Community Centre,' / 'Basant Lok, Vasant  Vihar, ' / 'New Delhi-110057'
i3 = [i for i, p in enumerate(ps) if txt(p) == 'Hero FinCorp Limited 34, Community Centre,']
assert len(i3) == 1
p = ps[i3[0]]
t_cc = [t for t in p.iter(q('t')) if t.text == '34, Community Centre,']
assert len(t_cc) == 1; t_cc[0].text = DLF1
assert txt(ps[i3[0] + 1]).strip().startswith('Basant Lok') and txt(ps[i3[0] + 2]).strip() == 'New Delhi-110057'
set_text(ps[i3[0] + 1], DLF2); set_text(ps[i3[0] + 2], DLF3)
# Schedule IV: single line '34, Community Centre, Basant Lok, Vasant Vihar, New Delhi-110057' after 'Hero FinCorp Limited'
i4 = [i for i, p in enumerate(ps) if txt(p) == '34, Community Centre, Basant Lok, Vasant Vihar, New Delhi-110057']
assert len(i4) == 1 and txt(ps[i4[0] - 1]).strip() == 'Hero FinCorp Limited'
set_text(ps[i4[0]], DLF1 + ' ' + DLF2 + ' ' + DLF3)
log.append('K11 Hero address in Schedule III (3 lines) and Schedule IV (1 line) -> DLF Downtown, Gurugram')

# ---------- checks + write ----------
xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
vis = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', xml.decode('utf8'))))
o, inv, cl = (len(re.findall(p, vis)) for p in (r'\{#', r'\{\^', r'\{/'))
assert o + inv == cl, (o, inv, cl)
assert vis.count('Community Centre') == 2, vis.count('Community Centre')     # parties clause + back-cover Registered Office
assert vis.count('" >""') + vis.count('>"" "') == 0 and b'w:val="3276"' not in xml and b'rot="19800000"' not in xml
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print('\n'.join(log)); print(f'checks: loops {o}+{inv}={cl}; Community Centre left only in Registered Office mentions (2)'); print('written', DST)
