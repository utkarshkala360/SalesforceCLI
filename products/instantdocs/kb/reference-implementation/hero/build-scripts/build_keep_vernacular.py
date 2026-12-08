r"""Entity v7 / Individual v7 = v6 + the VERNACULAR DECLARATION box kept on one page (Hero, 2026-11-29: "box is split
between two pages"): its bordered paragraphs get keepNext (all but the last) and keepLines (all).
Usage: python build_keep_vernacular.py <in.docx> <out.docx>"""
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
i = [k for k, el in enumerate(kids) if el.tag == q('p') and 'VERNACULAR DECLARATION' in txt(el)]
assert len(i) == 1, len(i)
box = []
for el in kids[i[0]:]:
    if el.tag != q('p') or el.find(q('pPr')) is None or el.find(q('pPr')).find(q('pBdr')) is None:
        break
    box.append(el)
assert len(box) >= 5, len(box)
ORDER_BEFORE = ('pStyle',)
for n, p in enumerate(box):
    ppr = p.find(q('pPr'))
    pos = 1 if (len(ppr) and etree.QName(ppr[0]).localname in ORDER_BEFORE) else 0
    if ppr.find(q('keepLines')) is None:
        ppr.insert(pos, etree.Element(q('keepLines')))
    if n < len(box) - 1 and ppr.find(q('keepNext')) is None:
        ppr.insert(pos, etree.Element(q('keepNext')))
xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print(f'vernacular declaration box: {len(box)} bordered paragraphs kept together -> {DST}')
