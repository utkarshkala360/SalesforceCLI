r"""v8 = v7 + side padding back in the date boxes (Hero, 2026-11-29: "valid thru date of driving license has 0 padding").
Earlier K10/J6 set lIns/rIns = 0 so 'dd-MM-yyyy' would not wrap at the hyphen; now 45720 EMU (3.6 pt, half of Word's
7.2 pt default) on the date text boxes only -- the date still fits on one line.
Usage: python build_pad_dates.py <in.docx> <out.docx>"""
import sys, zipfile
sys.path.insert(0, 'tools')
from lxml import etree
from photo_lib import q
sys.stdout.reconfigure(encoding='utf-8')
WPS = 'http://schemas.microsoft.com/office/word/2010/wordprocessingShape'
V = 'urn:schemas-microsoft-com:vml'
SRC, DST = sys.argv[1], sys.argv[2]
zin = zipfile.ZipFile(SRC)
root = etree.fromstring(zin.read('word/document.xml'))
n = nv = 0
# ONLY the date boxes changed by K10/J6 (most other boxes in Hero's template have 0 side padding by design)
DATE_KEYS = ('{nextRenewalDate}', '{passportExpiry}', '{dlExpiry}', 'Account.ExpiryDate__pc', 'Account.DL_Expiry_Date__pc')
W_ = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
for drawing in root.iter('{%s}drawing' % W_):
    tx = ''.join(t.text or '' for t in drawing.iter('{%s}t' % W_))
    if not any(k in tx for k in DATE_KEYS):
        continue
    for bp in drawing.iter('{%s}bodyPr' % WPS):
        if bp.get('lIns') == '0':
            bp.set('lIns', '45720'); bp.set('rIns', '45720'); n += 1
    ac = drawing.getparent()
    while ac is not None and etree.QName(ac).localname != 'AlternateContent':
        ac = ac.getparent()
    if ac is not None:
        for tb in ac.iter('{%s}textbox' % V):
            parts = (tb.get('inset') or '').split(',')
            if parts and parts[0] == '0':
                parts[0] = '3.6pt'
                if len(parts) > 2:
                    parts[2] = '3.6pt'
                tb.set('inset', ','.join(parts)); nv += 1
xml = etree.tostring(root, xml_declaration=True, encoding='UTF-8', standalone=True)
with zipfile.ZipFile(DST, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        zout.writestr(item, xml if item.filename == 'word/document.xml' else zin.read(item.filename))
print(f'side padding 3.6 pt restored on {n} text boxes (+{nv} VML fallbacks) -> {DST}')
