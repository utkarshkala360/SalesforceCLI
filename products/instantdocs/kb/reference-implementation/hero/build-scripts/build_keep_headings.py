r"""v9 = v8 + every section heading stays on the same page as its block (Hero, 2026-11-29: "heading should always be on
the same page as its associated block").  Each heading paragraph (A)-I) sections, DECLARATION, VERNACULAR DECLARATION,
ACKNOWLEDGEMENT SLIP) and every empty spacer paragraph between it and the block get keepNext; Word then moves the
heading to the next page together with the first line / first table row of its block.
Usage: python build_keep_headings.py <in.docx> <out.docx>"""
import sys, re, zipfile
sys.path.insert(0, 'tools')
from lxml import etree
from photo_lib import q
sys.stdout.reconfigure(encoding='utf-8')
SRC, DST = sys.argv[1], sys.argv[2]
zin = zipfile.ZipFile(SRC)
root = etree.fromstring(zin.read('word/document.xml'))
body = root.find(q('body'))
txt = lambda e: ''.join(t.text or '' for t in e.iter(q('t')))
HEAD = re.compile(r'\)\s*(SOURCING DETAILS|FINANCE\s+REQUIREMENT|APPLICANT INFORMATION|CO-APPLICANTS?\s*\((NON-)?INDIVIDUALS\)|'
                  r'GUARANTOR\s*\((NON-)?INDIVIDUALS\)|COLLATERAL OFFERED|DOCUMENTS SUBMITTED)|^\s*(VERNACULAR )?DECLARATION:\s*$')


def keep_next(p):
    ppr = p.find(q('pPr'))
    if ppr is None:
        ppr = etree.Element(q('pPr')); p.insert(0, ppr)
    if ppr.find(q('keepNext')) is None:
        ppr.insert(1 if (len(ppr) and etree.QName(ppr[0]).localname == 'pStyle') else 0, etree.Element(q('keepNext')))
        return 1
    return 0


kids = list(body)
heads = spacers = 0
for i, el in enumerate(kids):
    if el.tag != q('p') or not HEAD.search(txt(el)):
        continue
    heads += 1
    keep_next(el)
    for nx in kids[i + 1:]:
        if nx.tag == q('bookmarkEnd') or nx.tag == q('bookmarkStart'):
            continue
        if nx.tag == q('p') and not txt(nx).strip() and nx.find('.//' + q('drawing')) is None:
            spacers += keep_next(nx)
            continue
        break
assert heads >= 10, heads

# Sections D-H start on a new page (as in Conga's outputs): pageBreakBefore on the heading; manual page-break runs in
# the heading and in empty paragraphs right before it are removed so they cannot add an empty page.
NEWPAGE = re.compile(r'\)\s*(CO-APPLICANTS?\s*\((NON-)?INDIVIDUALS\)|GUARANTOR\s*\((NON-)?INDIVIDUALS\)|COLLATERAL OFFERED)')
kids = list(body)
newpage = brs = 0
for i, el in enumerate(kids):
    if el.tag != q('p') or not NEWPAGE.search(txt(el)):
        continue
    for br in [b for b in el.iter(q('br')) if b.get(q('type')) == 'page']:
        br.getparent().remove(br); brs += 1
    j = i - 1
    while j >= 0 and kids[j].tag in (q('p'), q('bookmarkEnd'), q('bookmarkStart')):
        e = kids[j]
        if e.tag == q('p'):
            if txt(e).strip() or e.find('.//' + q('drawing')) is not None:
                break
            for br in [b for b in e.iter(q('br')) if b.get(q('type')) == 'page']:
                br.getparent().remove(br); brs += 1
        j -= 1
    ppr = el.find(q('pPr'))
    if ppr is None:
        ppr = etree.Element(q('pPr')); el.insert(0, ppr)
    if ppr.find(q('pageBreakBefore')) is None:
        # schema order: pStyle, keepNext, keepLines, pageBreakBefore
        pos = 0
        for k, ch in enumerate(ppr):
            if etree.QName(ch).localname in ('pStyle', 'keepNext', 'keepLines'):
                pos = k + 1
        ppr.insert(pos, etree.Element(q('pageBreakBefore')))
        newpage += 1
print(f'sections D-H: {newpage} headings start a new page; {brs} manual page breaks removed')

# Trailing empty paragraphs after the acknowledgement slip spilled onto an empty last page: keep one, 1 pt high.
sect = body.find(q('sectPr'))
tail = []
for el in reversed(list(body)):
    if el is sect or el.tag in (q('bookmarkEnd'), q('bookmarkStart'), q('proofErr')):
        continue
    if el.tag == q('p') and not txt(el).strip() and el.find('.//' + q('drawing')) is None and el.find('.//' + q('br')) is None             and (el.find(q('pPr')) is None or el.find(q('pPr')).find(q('sectPr')) is None):
        tail.append(el)
        continue
    break
for el in tail[:-1]:
    body.remove(el)
if tail:
    last = tail[-1]
    ppr = last.find(q('pPr'))
    if ppr is None:
        ppr = etree.Element(q('pPr')); last.insert(0, ppr)
    for sp in ppr.findall(q('spacing')):
        ppr.remove(sp)
    ppr.insert(0, etree.Element(q('spacing'), {q('before'): '0', q('after'): '0', q('line'): '20', q('lineRule'): 'exact'}))
print(f'trailing empty paragraphs: {len(tail)} -> 1 (1 pt)')
xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print(f'{heads} headings + {spacers} spacer paragraphs set to keep with their block -> {DST}')
