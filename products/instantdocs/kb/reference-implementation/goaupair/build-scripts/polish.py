r"""Post-process a converted InstantDocs template (Go Au Pair).
  P1 curly quotes -> Word symbol characters (the engine straightens text quotes; Conga kept them curly)   [Hero K5]
  P2 paragraphs that hold only a hide/show section tag ({#X360ID.xHas} / {/X360ID.xHas}) -> 1 pt high, so they
     add no space and pagination stays as in Conga
Usage: py polish.py in.docx out.docx"""
import sys, re, zipfile, copy
from lxml import etree
sys.stdout.reconfigure(encoding='utf-8')
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
q = lambda n: f'{{{W}}}{n}'
XS = '{http://www.w3.org/XML/1998/namespace}space'
QUOTES = {'“': '201C', '”': '201D', '‘': '2018', '’': '2019'}
SRC, DST = sys.argv[1], sys.argv[2]
zin = zipfile.ZipFile(SRC)

styles = etree.fromstring(zin.read('word/styles.xml'))
dflt = styles.find(f'.//{q("docDefaults")}//{q("rFonts")}')
DEFAULT_FONT = (dflt.get(q('ascii')) if dflt is not None else None) or 'Arial'
stats = {'quotes': 0, 'runs': 0, 'tiny': 0}


def fix_quotes(root):
    for r in list(root.iter(q('r'))):
        ts = r.findall(q('t'))
        if len(ts) != 1 or not ts[0].text or not any(c in ts[0].text for c in QUOTES):
            continue
        if r.find(q('sym')) is not None or r.find(q('br')) is not None or r.find(q('tab')) is not None:
            continue
        if '{' in ts[0].text or '}' in ts[0].text:
            continue
        rpr = r.find(q('rPr'))
        fonts = rpr.find(q('rFonts')) if rpr is not None else None
        font = ((fonts.get(q('ascii')) or fonts.get(q('hAnsi'))) if fonts is not None else None) or DEFAULT_FONT
        parent, idx = r.getparent(), list(r.getparent()).index(r)
        new = []
        for part in re.split('([“”‘’])', ts[0].text):
            if not part:
                continue
            nr = etree.Element(q('r'), dict(r.attrib))
            if rpr is not None:
                nr.append(copy.deepcopy(rpr))
            if part in QUOTES:
                etree.SubElement(nr, q('sym'), {q('font'): font, q('char'): QUOTES[part]}); stats['quotes'] += 1
            else:
                t = etree.SubElement(nr, q('t')); t.text = part; t.set(XS, 'preserve')
            new.append(nr)
        parent.remove(r)
        for j, nr in enumerate(new):
            parent.insert(idx + j, nr)
        stats['runs'] += 1


def tiny_section_paras(root):
    for p in root.iter(q('p')):
        txt = ''.join(t.text or '' for t in p.iter(q('t'))).strip()
        if not re.fullmatch(r'\{[#/^]X360ID\.[A-Za-z0-9_]+Has\}', txt):
            continue
        ppr = p.find(q('pPr'))
        if ppr is None:
            ppr = etree.Element(q('pPr')); p.insert(0, ppr)
        for sp in ppr.findall(q('spacing')):
            ppr.remove(sp)
        ppr.append(etree.Element(q('spacing'), {q('before'): '0', q('after'): '0', q('line'): '20', q('lineRule'): 'exact'}))
        for r in p.iter(q('r')):
            rpr = r.find(q('rPr'))
            if rpr is None:
                rpr = etree.Element(q('rPr')); r.insert(0, rpr)
            for sz in rpr.findall(q('sz')):
                rpr.remove(sz)
            rpr.append(etree.Element(q('sz'), {q('val'): '2'}))
        stats['tiny'] += 1


parts = {}
for n in zin.namelist():
    if re.match(r'word/(document|header\d*|footer\d*)\.xml$', n):
        root = etree.fromstring(zin.read(n))
        fix_quotes(root)
        tiny_section_paras(root)
        parts[n] = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, parts.get(item.filename) or zin.read(item.filename))
print(f"P1 curly quotes -> symbols: {stats['quotes']} in {stats['runs']} runs (font default {DEFAULT_FONT}) | "
      f"P2 hide-tag paragraphs made 1 pt: {stats['tiny']} -> {DST}")
