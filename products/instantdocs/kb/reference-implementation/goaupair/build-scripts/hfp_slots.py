r"""Host Family Profile: replace Conga's photo tables with fixed photo slots for 360 InstantDocs.

Conga (per photo table):  row A  {{TABLEGROUP:AccountFiles:File_Category_Name:Show}}   (category heading per group)
                          row B  {{TableStart:X}}Caption: {{Caption}} | {{IMAGE:Conga-File-URL:W=200}}{{TableEnd:X}}
InstantDocs cannot render an image from a loop row, so each photo gets its own slot n (1..N):
  heading row (only when grouped):  {#X360ID.<p>NHead}{X360ID.<p>NCat} | {/X360ID.<p>NHead}   (row hidden unless the
                                     category changes at this photo - same as Conga's group heading)
  photo row:  {#X360ID.<p>NOn}Caption: {X360ID.<p>NCap} | [150 pt frame]{#Pages(X360ID.<p>NImg)}{%page}{/} {/X360ID.<p>NOn}
A section that starts in the first cell and ends in the last cell of one row repeats/hides that whole row.
Usage: py hfp_slots.py in_merged.docx out.docx"""
import sys, re, zipfile, copy
from lxml import etree
sys.stdout.reconfigure(encoding='utf-8')
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
q = lambda n: f'{{{W}}}{n}'
XS = '{http://www.w3.org/XML/1998/namespace}space'
import os
SLOTS = [('AccountFiles', 'af', int(os.environ.get('AF', 60))), ('AccountFiles2', 'ao', int(os.environ.get('AO', 40)))]
IMG_TWIPS = 3000          # Conga W=200 px = 150 pt
IMG_PX = 200              # {#Pages(key, 200)} -> 150 pt wide, aspect ratio kept (tested 2 Dec 2026)


def text(e):
    return ''.join(t.text or '' for t in e.iter(q('t')))


def set_cell_text(tc, new):
    """Keep the cell's first paragraph and first run formatting, replace all its text."""
    ps = tc.findall(q('p'))
    for p in ps[1:]:
        tc.remove(p)
    p = ps[0]
    runs = p.findall(q('r'))
    rpr = copy.deepcopy(runs[0].find(q('rPr'))) if runs and runs[0].find(q('rPr')) is not None else None
    for r in runs:
        p.remove(r)
    r = etree.SubElement(p, q('r'))
    if rpr is not None:
        r.append(rpr)
    t = etree.SubElement(r, q('t')); t.text = new; t.set(XS, 'preserve')


def replace_in_cell(tc, mapping):
    for t in tc.iter(q('t')):
        s = t.text or ''
        for a, b in mapping.items():
            s = s.replace(a, b)
        t.text = s
        t.set(XS, 'preserve')


def image_frame(tag):
    """A borderless 1x1 table of fixed width holding the image tag (keeps the photo at Conga's 150 pt)."""
    tbl = etree.Element(q('tbl'))
    pr = etree.SubElement(tbl, q('tblPr'))
    etree.SubElement(pr, q('tblW'), {q('w'): str(IMG_TWIPS), q('type'): 'dxa'})
    etree.SubElement(pr, q('tblLayout'), {q('type'): 'fixed'})
    b = etree.SubElement(pr, q('tblBorders'))
    for s in ('top', 'left', 'bottom', 'right', 'insideH', 'insideV'):
        etree.SubElement(b, q(s), {q('val'): 'nil'})
    cm = etree.SubElement(pr, q('tblCellMar'))
    for s in ('left', 'right'):
        etree.SubElement(cm, q(s), {q('w'): '0', q('type'): 'dxa'})
    g = etree.SubElement(tbl, q('tblGrid')); etree.SubElement(g, q('gridCol'), {q('w'): str(IMG_TWIPS)})
    tr = etree.SubElement(tbl, q('tr')); tc = etree.SubElement(tr, q('tc'))
    tcpr = etree.SubElement(tc, q('tcPr')); etree.SubElement(tcpr, q('tcW'), {q('w'): str(IMG_TWIPS), q('type'): 'dxa'})
    p = etree.SubElement(tc, q('p')); r = etree.SubElement(p, q('r')); t = etree.SubElement(r, q('t')); t.text = tag
    return tbl


zin = zipfile.ZipFile(sys.argv[1])
root = etree.fromstring(zin.read('word/document.xml'))
done = []
for alias, pre, n in SLOTS:
    tbl = next(t for t in root.iter(q('tbl')) if '{{TableStart:' + alias + '}}' in text(t))
    rows = tbl.findall(q('tr'))
    photo_tpl = next(r for r in rows if '{{TableStart:' + alias + '}}' in text(r))
    head_tpl = next((r for r in rows if 'TABLEGROUP:' + alias + ':' in text(r)), None)
    pos = min(list(tbl).index(r) for r in (photo_tpl, head_tpl) if r is not None)
    for r in (photo_tpl, head_tpl):
        if r is not None:
            tbl.remove(r)
    new_rows = []
    for i in range(1, n + 1):
        k = f'X360ID.{pre}{i}'
        if head_tpl is not None:
            h = copy.deepcopy(head_tpl)
            c1 = h.find(q('tc'))
            pr = c1.find(q('tcPr'))
            if pr is not None:
                for gs in pr.findall(q('gridSpan')):
                    pr.remove(gs)
                w = pr.find(q('tcW'))
                if w is not None:
                    w.set(q('w'), str(int(w.get(q('w'))) // 2))
            c2 = copy.deepcopy(c1)
            c1.addnext(c2)
            set_cell_text(c1, '{#' + k + 'Head}{' + k + 'Cat}')
            set_cell_text(c2, '{/' + k + 'Head}')
            new_rows.append(h)
        r = copy.deepcopy(photo_tpl)
        c1, c2 = r.findall(q('tc'))[:2]
        replace_in_cell(c1, {'{{TableStart:' + alias + '}}': '{#' + k + 'On}', '{{Caption}}': '{' + k + 'Cap}'})
        # image cell: [frame with the image] then a paragraph closing the row section
        for p in c2.findall(q('p')):
            c2.remove(p)
        mode = os.environ.get('IMG', 'para')   # 'frame' (nested table) crashes the engine: Maximum call stack size exceeded
        if mode == 'frame':
            c2.append(image_frame('{#Pages(' + k + 'Img)}{%page}{/}'))
            p = etree.SubElement(c2, q('p')); rr = etree.SubElement(p, q('r')); t = etree.SubElement(rr, q('t'))
            t.text = '{/' + k + 'On}'
        elif mode == 'para':          # image paragraph, then closing paragraph
            for txt in ('{#Pages(' + k + 'Img, ' + str(IMG_PX) + ')}{%page}{/}', '{/' + k + 'On}'):
                p = etree.SubElement(c2, q('p')); rr = etree.SubElement(p, q('r')); t = etree.SubElement(rr, q('t'))
                t.text = txt
        else:                         # 'noimg': no image at all (isolates the row section itself)
            p = etree.SubElement(c2, q('p')); rr = etree.SubElement(p, q('r')); t = etree.SubElement(rr, q('t'))
            t.text = '{X360ID.' + pre + str(i) + 'Cat}{/' + k + 'On}'
        new_rows.append(r)
    for j, nr in enumerate(new_rows):
        tbl.insert(pos + j, nr)
    done.append(f'{alias}: {n} slots{" + headings" if head_tpl is not None else ""}')

xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
assert b'TABLEGROUP' not in xml and b'IMAGE:Conga' not in xml
with zipfile.ZipFile(sys.argv[2], 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print('; '.join(done), '->', sys.argv[2])
