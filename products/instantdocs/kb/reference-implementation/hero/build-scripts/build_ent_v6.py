r"""LAP App Form ENTITY  v6 = v5 + company co-applicant / guarantor address blocks (Hero, 2026-11-29):
K15 The filled corporate forms printed one block per linked address ({#addresses} loop over Address__c records linked to
    the Guarantor_Co_Applicant__c, a link only Conga's button created) -> usually none.  Now always the three blocks of
    Conga's blank form, "Registered Address:", "Correpondence/Permanent Address:", "Current Office Address:", each
    filled from the company's own Address__c records (LAPAppFormEntityDataSet keys reg*/perm*/off*), blank if missing.
K16 Party row minimum height: tuned so the last company form does not spill an empty bordered strip onto a new page
    (value set by ROW_H below; was 13323 / 10080 twips).
Usage: python build_ent_v6.py <v5.docx> <v6.docx>"""
import sys, re, zipfile, html, copy
sys.path.insert(0, 'tools')
from lxml import etree
from photo_lib import q, XS, renumber_ids
sys.stdout.reconfigure(encoding='utf-8')
SRC, DST = sys.argv[1], sys.argv[2]
ROW_H = {'coAppCorp': None, 'guarantorCorp': None}     # None = keep
if len(sys.argv) > 3:
    ROW_H['coAppCorp'] = int(sys.argv[3]); ROW_H['guarantorCorp'] = int(sys.argv[4])
zin = zipfile.ZipFile(SRC)
root = etree.fromstring(zin.read('word/document.xml'))
log = []
BLOCKS = [('reg', 'Registered Address'), ('perm', 'Correpondence/Permanent Address'), ('off', 'Current Office Address')]
FIELDS = {'address': 'Address', 'city': 'City', 'state': 'State', 'pin': 'Pin', 'landmark': 'Landmark',
          'stdCode': 'StdCode', 'tel': 'Tel', 'propertyTypeIfNotOffice': 'PropertyType'}

for key in ('coAppCorp', 'guarantorCorp'):
    tr = [tr for tr in root.iter(q('tr')) if any(t.text and '{#X360ID.%s}' % key in t.text for t in tr.iter(q('t')))]
    assert len(tr) == 1, (key, len(tr)); tr = tr[0]
    nested = [tb for tb in tr.iter(q('tbl')) if any('{#addresses}' in (t.text or '') for t in tb.iter(q('t')))]
    assert len(nested) == 1, len(nested); tb = nested[0]
    parent = tb.getparent(); pos = list(parent).index(tb); parent.remove(tb)
    for n, (pfx, label) in enumerate(BLOCKS):
        cp = copy.deepcopy(tb)
        TXBX = '{http://schemas.openxmlformats.org/wordprocessingml/2006/main}txbxContent'
        for p in cp.iter(q('p')):
            # the paragraph's OWN text runs only (not the text inside anchored text boxes)
            own = [t for t in p.iter(q('t')) if next((a for a in t.iterancestors() if a.tag in (q('p'), TXBX)), None) is p]
            hit = [k for k, t in enumerate(own) if t.text and '{addressType}' in t.text]
            if not hit:
                continue
            k0 = hit[0]
            own[k0].text = own[k0].text.replace('{addressType}', label); own[k0].set(XS, 'preserve')
            if pfx == 'perm':
                # two lines like the applicant block ("Correspondence/" + "Permanent Address*:"); the label box is narrow
                t0 = own[k0]; before, after = t0.text.split('Correpondence/', 1)
                t0.text = before + 'Correpondence/'
                r0 = t0.getparent()
                etree.SubElement(r0, q('br'))
                t1 = etree.SubElement(r0, q('t')); t1.text = after; t1.set(XS, 'preserve')
                own.insert(k0 + 1, t1); k0 += 1
            # drop the "*" (and spaces) between the label and its ":" -- it may sit in the next run(s)
            lab = label if pfx != 'perm' else 'Permanent Address'
            joined = ''.join(t.text or '' for t in own[k0:])
            m = re.match(re.escape(own[k0].text.split(lab)[0] + lab) + r'(\s*\*\s*):', joined)
            if m:
                cut = len(m.group(1)); pos0 = len(own[k0].text.split(lab)[0] + lab)
                for t in own[k0:]:
                    txt = t.text or ''
                    if pos0 >= len(txt):
                        pos0 -= len(txt); continue
                    take = min(cut, len(txt) - pos0)
                    t.text = txt[:pos0] + txt[pos0 + take:]; cut -= take; pos0 = 0
                    if cut == 0:
                        break
        for t in cp.iter(q('t')):
            if not t.text:
                continue
            s = t.text.replace('{#addresses}', '').replace('{/addresses}', '').replace('{currentPrefix}', '').replace('{correspondencePrefix}', '')
            def ren(m):
                inner = m.group(1)
                return '{%s%s}' % (pfx, FIELDS[inner]) if inner in FIELDS else m.group(0)
            s = re.sub(r'\{([A-Za-z]+)\}', ren, s)
            if s != t.text:
                t.text = s; t.set(XS, 'preserve')
        left = set(re.findall(r'\{[^{}]*\}', ''.join(t.text or '' for t in cp.iter(q('t')))))
        assert all(x[1:-1].startswith(pfx) for x in left), (key, pfx, left)
        renumber_ids(cp, root)
        parent.insert(pos + n, cp)
    if ROW_H[key]:
        h = tr.find(q('trPr')).find(q('trHeight'))
        old = h.get(q('val')); h.set(q('val'), str(ROW_H[key]))
        log.append(f'K16 {key} row min height {old} -> {ROW_H[key]}')
    log.append(f'K15 {key}: 3 fixed address blocks (Registered / Correpondence-Permanent / Current Office)')

# ---- K16 empty page after the company co-applicant table ----
body = root.find(q('body'))
kids = list(body)
ti = [k for k, el in enumerate(kids) if el.tag == q('tbl') and any(t.text and '{#X360ID.coAppCorp}' in t.text for t in el.iter(q('t')))]
assert len(ti) == 1
k = ti[0]
p1, tiny, p2, head = kids[k + 1], kids[k + 2], kids[k + 3], kids[k + 4]
txt = lambda e: ''.join(t.text or '' for t in e.iter(q('t')))
assert p1.tag == q('p') and not txt(p1).strip() and p1.find('.//' + q('br')) is not None, 'p1'
assert tiny.tag == q('tbl') and not txt(tiny).strip(), 'tiny table'
assert p2.tag == q('p') and not txt(p2).strip() and p2.find('.//' + q('br')) is not None, 'p2'
assert 'GUARANTOR (NON-INDIVIDUALS)' in txt(head), 'heading'
body.remove(p1); body.remove(tiny)
for br in list(p2.iter(q('br'))):
    br.getparent().remove(br)
ppr = p2.find(q('pPr'))
if ppr is None:
    ppr = etree.Element(q('pPr')); p2.insert(0, ppr)
for sp in ppr.findall(q('spacing')):
    ppr.remove(sp)
ppr.insert(0, etree.Element(q('spacing'), {q('before'): '0', q('after'): '0', q('line'): '20', q('lineRule'): 'exact'}))
hp = head.find(q('pPr'))
if hp is None:
    hp = etree.Element(q('pPr')); head.insert(0, hp)
if hp.find(q('keepNext')) is None:
    pos = 1 if (len(hp) and etree.QName(hp[0]).localname == 'pStyle') else 0
    hp.insert(pos, etree.Element(q('keepNext')))
log.append('K16 removed the page break / empty table / page break after the company co-applicant table (empty page); heading E kept with its table')

xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
vis = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', xml.decode('utf8'))))
o, inv, cl = (len(re.findall(p, vis)) for p in (r'\{#', r'\{\^', r'\{/'))
assert o + inv == cl, (o, inv, cl)
assert '{#addresses}' not in vis
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print('\n'.join(log)); print(f'checks: loops {o}+{inv}={cl}'); print('written', DST)
