"""Helpers: replace a floating photo text box by a floating (positioned) one-cell table holding an InstantDocs image.
InstantDocs %Img works with top-level X360ID values, in table cells and floating tables, but NOT inside text boxes
(scratch tests T4/W1-W5, 2026-11-29)."""
import copy, random
from lxml import etree
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
WP = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing'
W14 = 'http://schemas.microsoft.com/office/word/2010/wordml'
MC = 'http://schemas.openxmlformats.org/markup-compatibility/2006'
q = lambda t: '{%s}%s' % (W, t)
XS = '{http://www.w3.org/XML/1998/namespace}space'
EMU_PER_TWIP = 635


def photo_runs(scope, marker):
    """w:r elements (with their mc:AlternateContent) whose text box contains marker"""
    out = []
    for t in scope.iter(q('t')):
        if t.text and marker in t.text:
            ac = next((a for a in t.iterancestors() if a.tag == '{%s}AlternateContent' % MC), None)
            if ac is None:
                continue
            r = ac.getparent()
            while r is not None and r.tag != q('r'):
                r = r.getparent()
            if r is not None and r not in out:
                out.append(r)
    return out


def anchor_geometry(run):
    an = next(run.iter('{%s}anchor' % WP))
    ph, pv, ext = an.find('{%s}positionH' % WP), an.find('{%s}positionV' % WP), an.find('{%s}extent' % WP)
    x = int(ph.findtext('{%s}posOffset' % WP) or 0) // EMU_PER_TWIP
    y = int(pv.findtext('{%s}posOffset' % WP) or 0) // EMU_PER_TWIP
    return x, y, int(ext.get('cx')) // EMU_PER_TWIP, int(ext.get('cy')) // EMU_PER_TWIP, ph.get('relativeFrom'), pv.get('relativeFrom')


def floating_photo_table(x, y, w, h, key, placeholder, img_w=110, img_h=145):
    """placeholder text + {%Img(key, w, h)} in a bordered, positioned one-cell table"""
    t = etree.Element(q('tbl'))
    pr = etree.SubElement(t, q('tblPr'))
    etree.SubElement(pr, q('tblpPr'), {q('leftFromText'): '0', q('rightFromText'): '0', q('vertAnchor'): 'text',
                                        q('horzAnchor'): 'text', q('tblpX'): str(x), q('tblpY'): str(y)})
    etree.SubElement(pr, q('tblOverlap'), {q('val'): 'overlap'})
    etree.SubElement(pr, q('tblW'), {q('w'): str(w), q('type'): 'dxa'})
    b = etree.SubElement(pr, q('tblBorders'))
    for s in ('top', 'left', 'bottom', 'right'):
        etree.SubElement(b, q(s), {q('val'): 'single', q('sz'): '4', q('space'): '0', q('color'): '000000'})
    etree.SubElement(pr, q('tblLayout'), {q('type'): 'fixed'})
    mar = etree.SubElement(pr, q('tblCellMar'))
    for s in ('left', 'right'):
        etree.SubElement(mar, q(s), {q('w'): '30', q('type'): 'dxa'})
    g = etree.SubElement(t, q('tblGrid')); etree.SubElement(g, q('gridCol'), {q('w'): str(w)})
    tr = etree.SubElement(t, q('tr'))
    trpr = etree.SubElement(tr, q('trPr'))
    etree.SubElement(trpr, q('trHeight'), {q('val'): str(h), q('hRule'): 'exact'})
    tc = etree.SubElement(tr, q('tc'))
    tcpr = etree.SubElement(tc, q('tcPr'))
    etree.SubElement(tcpr, q('tcW'), {q('w'): str(w), q('type'): 'dxa'})
    etree.SubElement(tcpr, q('vAlign'), {q('val'): 'center'})
    p = etree.SubElement(tc, q('p'))
    ppr = etree.SubElement(p, q('pPr'))
    etree.SubElement(ppr, q('spacing'), {q('before'): '0', q('after'): '0'})
    etree.SubElement(ppr, q('jc'), {q('val'): 'center'})
    r = etree.SubElement(p, q('r'))
    rpr = etree.SubElement(r, q('rPr'))
    etree.SubElement(rpr, q('rFonts'), {q('ascii'): 'Trebuchet MS', q('hAnsi'): 'Trebuchet MS'})
    etree.SubElement(rpr, q('sz'), {q('val'): '17'}); etree.SubElement(rpr, q('szCs'), {q('val'): '17'})
    tt = etree.SubElement(r, q('t'))
    # No {#key}/{^key} sections around the image: a section on a top-level X360ID value inside an X360ID loop makes
    # generation fail ("Multi error", test B1).  The placeholder text comes from the row ('' when there is a photo)
    # and %Img with an empty value prints nothing (tests B3 [borrower co. D]/[borrower co. C]/[person]).
    tt.text = '%s{%%Img(%s, %d, %d)}' % (placeholder, key, img_w, img_h)
    tt.set(XS, 'preserve')
    return t


def replace_photo_box(scope, marker, key, placeholder):
    """remove the photo text box(es) holding marker inside scope and put a floating photo table in its place"""
    runs = photo_runs(scope, marker)
    assert len(runs) == 1, (marker, len(runs))
    r = runs[0]
    x, y, w, h, hrel, vrel = anchor_geometry(r)
    p = next(a for a in r.iterancestors() if a.tag == q('p'))
    p_parent = p.getparent()
    r.getparent().remove(r)
    tbl = floating_photo_table(x, y, w, h, key, placeholder)
    p_parent.insert(list(p_parent).index(p), tbl)
    return (x, y, w, h, hrel, vrel)


def renumber_ids(el, root):
    used_doc = {int(d.get('id')) for d in root.iter('{%s}docPr' % WP) if d.get('id', '').isdigit()}
    nxt = max(used_doc | {0}) + 1
    for d in el.iter('{%s}docPr' % WP):
        d.set('id', str(nxt)); nxt += 1
    used = {p.get('{%s}paraId' % W14) for p in root.iter(q('p'))}
    rnd = random.Random(nxt)
    for p in el.iter(q('p')):
        if p.get('{%s}paraId' % W14):
            while True:
                pid = '%08X' % rnd.randrange(0x10000000, 0x7FFFFFFF)
                if pid not in used:
                    break
            used.add(pid); p.set('{%s}paraId' % W14, pid)
