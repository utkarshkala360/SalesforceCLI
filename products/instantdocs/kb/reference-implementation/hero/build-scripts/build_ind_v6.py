r"""LAP App Form INDIVIDUAL  v6 = transplant(v1, Entity v6) -> build_ind_v4 -> build_ind_v5 steps, then:
N1 Same empty-page fix as Entity K16: after the company co-applicant table the Individual template had
   page break / empty one-row table / page break before "E) GUARANTOR (NON-INDIVIDUALS)" -> an empty page.
Usage: python build_ind_v6.py <ind_after_v5_steps.docx> <ind_v6.docx>"""
import sys, re, zipfile, html
sys.path.insert(0, 'tools')
from lxml import etree
from photo_lib import q
sys.stdout.reconfigure(encoding='utf-8')
SRC, DST = sys.argv[1], sys.argv[2]
zin = zipfile.ZipFile(SRC)
root = etree.fromstring(zin.read('word/document.xml'))
body = root.find(q('body'))
kids = list(body)
txt = lambda e: ''.join(t.text or '' for t in e.iter(q('t')))
ti = [k for k, el in enumerate(kids) if el.tag == q('tbl') and '{#X360ID.coAppCorp}' in txt(el)]
assert len(ti) == 1
k = ti[0]
seq = kids[k + 1:k + 6]
print('after table:', [(etree.QName(e).localname, txt(e)[:30], e.find('.//' + q('br')) is not None) for e in seq])
head_i = next(i for i, e in enumerate(seq) if 'GUARANTOR (NON-INDIVIDUALS)' in txt(e))
between = seq[:head_i]
head = seq[head_i]
assert all(not txt(e).strip() for e in between), 'unexpected content between table and heading'
keep = None
for e in between:
    if e.tag == q('p') and keep is None:
        keep = e
        continue
    body.remove(e)
assert keep is not None
for br in list(keep.iter(q('br'))):
    br.getparent().remove(br)
ppr = keep.find(q('pPr'))
if ppr is None:
    ppr = etree.Element(q('pPr')); keep.insert(0, ppr)
for sp in ppr.findall(q('spacing')):
    ppr.remove(sp)
ppr.insert(0, etree.Element(q('spacing'), {q('before'): '0', q('after'): '0', q('line'): '20', q('lineRule'): 'exact'}))
hp = head.find(q('pPr'))
if hp is None:
    hp = etree.Element(q('pPr')); head.insert(0, hp)
if hp.find(q('keepNext')) is None:
    hp.insert(1 if (len(hp) and etree.QName(hp[0]).localname == 'pStyle') else 0, etree.Element(q('keepNext')))
# the heading itself must not start with its own page break
for br in list(head.iter(q('br'))):
    if br.get(q('type')) == 'page':
        br.getparent().remove(br)
xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
vis = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', xml.decode('utf8'))))
o, inv, cl = (len(re.findall(p, vis)) for p in (r'\{#', r'\{\^', r'\{/'))
assert o + inv == cl, (o, inv, cl)
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print(f'N1 removed {len(between) - 1} elements between the company co-applicant table and heading E; checks loops {o}+{inv}={cl}')
print('written', DST)
