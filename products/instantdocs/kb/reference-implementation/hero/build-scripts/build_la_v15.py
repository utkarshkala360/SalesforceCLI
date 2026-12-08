"""v15 = v14 + parity fixes found by generating [borrower co. A] (DocGen-00112) and diffing against Conga's [borrower co. A] PDF.
K12 KFS 5. Details of the Co-Borrower/s: "Name: {Name}" gets All Caps (Conga: [Hero reviewer R]; v14 gave [Hero reviewer R]).
K13 "{Approved_ROI__c}% p.a." -> "{Approved_ROI__c} % p.a." and "{UBL_Annual_Percentage_Rate_APR__c}%" -> "... %"
    (Conga: "21 % p.a.", "16.26 %").
K14 Curly quotes: the InstantDocs engine rewrites every curly quote in text (“ ” ‘ ’) to straight quotes; Conga keeps
    them curly.  Each curly quote is stored as a Word symbol character <w:sym w:font=".." w:char="201C"/> in its own
    run (same formatting), which is not text, so the engine leaves it alone.  No tag contains a curly quote.
Usage: python build_la_v15.py <v14.docx> <v15.docx>"""
import sys, re, zipfile, html, copy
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

def add_caps(r):
    rpr = r.find(q('rPr'))
    if rpr is None:
        rpr = etree.Element(q('rPr')); r.insert(0, rpr)
    if rpr.find(q('caps')) is not None: return False
    order = ['rStyle', 'rFonts', 'b', 'bCs', 'i', 'iCs']      # caps comes right after these in the schema
    pos = 0
    for k, ch in enumerate(rpr):
        if etree.QName(ch).localname in order: pos = k + 1
    rpr.insert(pos, etree.Element(q('caps'))); return True

# ---- K12 ----
n12 = 0
for tr in root.iter(q('tr')):
    if 'X360ID.coBorrower' not in txt(tr): continue
    for r in tr.iter(q('r')):
        if r.findtext(q('t')) and '{Name}' in r.findtext(q('t')):
            n12 += add_caps(r)
assert n12 == 5, n12
log.append(f'K12 KFS co-borrower Name: All Caps on {n12} runs')

# ---- K13 ----
n13 = 0
for tag in ('{Approved_ROI__c}', '{UBL_Annual_Percentage_Rate_APR__c}'):
    hit = False
    for r in root.iter(q('r')):
        t = r.find(q('t'))
        if t is None or not t.text or tag not in t.text: continue
        if tag + '%' in t.text:
            t.text = t.text.replace(tag + '%', tag + ' %'); t.set(XS, 'preserve'); hit = True; break
        if t.text.endswith(tag):                                  # % starts the next text run
            nxt = r.getnext()
            while nxt is not None and (nxt.tag != q('r') or nxt.find(q('t')) is None): nxt = nxt.getnext()
            nt = nxt.find(q('t'))
            assert nt.text.startswith('%'), nt.text
            nt.text = ' ' + nt.text; nt.set(XS, 'preserve'); hit = True; break
    assert hit, tag; n13 += 1
log.append(f'K13 space before % after {n13} tags (ROI, APR)')

# ---- K14 ----
QUOTES = {'“': '201C', '”': '201D', '‘': '2018', '’': '2019'}
n14r = n14q = 0
for r in list(root.iter(q('r'))):
    ts = r.findall(q('t'))
    if len(ts) != 1 or not ts[0].text or not any(c in ts[0].text for c in QUOTES): continue
    if r.find(q('sym')) is not None or r.find(q('br')) is not None or r.find(q('tab')) is not None: continue
    text = ts[0].text
    rpr = r.find(q('rPr'))
    fonts = rpr.find(q('rFonts')) if rpr is not None else None
    font = (fonts.get(q('ascii')) or fonts.get(q('hAnsi'))) if fonts is not None else None
    font = font or 'Arial'
    parent = r.getparent(); idx = list(parent).index(r)
    parts = re.split('([“”‘’])', text)
    new = []
    for part in parts:
        if not part: continue
        nr = etree.Element(q('r'), dict(r.attrib))
        if rpr is not None: nr.append(copy.deepcopy(rpr))
        if part in QUOTES:
            etree.SubElement(nr, q('sym'), {q('font'): font, q('char'): QUOTES[part]}); n14q += 1
        else:
            t = etree.SubElement(nr, q('t')); t.text = part; t.set(XS, 'preserve')
        new.append(nr)
    parent.remove(r)
    for j, nr in enumerate(new): parent.insert(idx + j, nr)
    n14r += 1
log.append(f'K14 curly quotes -> symbol characters: {n14q} quotes in {n14r} runs')

xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
vis = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', xml.decode('utf8'))))
left = sum(vis.count(c) for c in QUOTES)
o, inv, cl = (len(re.findall(p, vis)) for p in (r'\{#', r'\{\^', r'\{/'))
assert o + inv == cl, (o, inv, cl)
assert vis.count('" >""') + vis.count('>"" "') == 0 and b'w:val="3276"' not in xml and b'rot="19800000"' not in xml
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print('\n'.join(log)); print(f'checks: loops {o}+{inv}={cl}; curly quotes left as text: {left}'); print('written', DST)
