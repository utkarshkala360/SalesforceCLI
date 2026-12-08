r"""Build the three scratch-test templates for Go Au Pair (proof of the InstantDocs features the CCSA package needs).
T1 = appendPdf at top + base field + Adobe tag via wrapper + one image (scalar)
T2 = T1 + a raw Adobe Sign tag typed in the template
T3 = T2 + a repeating table with one image per row
Usage: py -I make_scratch.py <outdir>"""
import sys, zipfile, os
from xml.sax.saxutils import escape

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

CT = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>')
DOCRELS = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
           '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
           '<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
           'Target="styles.xml"/></Relationships>')
STYLES = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
          '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:cs="Arial"/>'
          '<w:sz w:val="20"/></w:rPr></w:rPrDefault></w:docDefaults>'
          '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style></w:styles>')
RELS = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
        'Target="word/document.xml"/></Relationships>')
W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'


def p(text, bold=False):
    rpr = '<w:rPr><w:b/></w:rPr>' if bold else ''
    return f'<w:p><w:r>{rpr}<w:t xml:space="preserve">{escape(text)}</w:t></w:r></w:p>'


PAGEBREAK = '<w:p><w:r><w:br w:type="page"/></w:r></w:p>'


def cell(text, w=3000):
    return (f'<w:tc><w:tcPr><w:tcW w:w="{w}" w:type="dxa"/></w:tcPr>'
            f'<w:p><w:r><w:t xml:space="preserve">{escape(text)}</w:t></w:r></w:p></w:tc>')


def table(rows):
    b = ''.join(f'<w:{s} w:val="single" w:sz="4" w:space="0" w:color="999999"/>'
                for s in ('top', 'left', 'bottom', 'right', 'insideH', 'insideV'))
    return ('<w:tbl><w:tblPr><w:tblW w:w="9000" w:type="dxa"/><w:tblBorders>' + b + '</w:tblBorders></w:tblPr>'
            '<w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="3000"/><w:gridCol w:w="4000"/></w:tblGrid>'
            + ''.join('<w:tr>' + ''.join(cell(c, w) for c, w in zip(r, (2000, 3000, 4000))) + '</w:tr>' for r in rows)
            + '</w:tbl>')


def doc(body):
    return (f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document {W}><w:body>{body}'
            '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1080" w:right="1080" w:bottom="1080" '
            'w:left="1080" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>')


t1 = ('<w:p><w:r><w:t>{:appendPdf X360ID.coverSheet}</w:t></w:r></w:p>' + PAGEBREAK
      + p('360 InstantDocs scratch test - Go Au Pair (delete after testing)', True)
      + p('HFApp: {Name}   Account: {Account__r.Name}   Opp no: {Opportunity_Number__c}')
      + p('Adobe tag from wrapper: {X360ID.tagApInitials}')
      + p('Scalar image below:')
      + '<w:p><w:r><w:t>{#Pages(X360ID.photo1)}{%page}{/}</w:t></w:r></w:p>'
      + p('End of T1'))
t2 = t1 + p('Raw Adobe tag typed in template: {{*Int_es_:signer1:initials}}') + p('End of T2')
t3 = (t2 + p('Photos table:', True)
      + table([('Category', 'Caption', 'Photo'),
               ('{#X360ID.photos}{category}', '{caption}', '{#Pages(fileId)}{%page}{/}{/X360ID.photos}')])
      + p('End of T3'))

t4 = ('<w:p><w:r><w:t>{#Pages(X360ID.coverSheet)}{%page}{/}</w:t></w:r></w:p>'
      + p('T4: cover sheet rendered with Pages at the top; this text should be on page 2', True)
      + p('HFApp: {Name}   Account: {Account__r.Name}'))

t3b = (p('T3b: photos table (no raw Adobe tag)', True)
       + table([('Category', 'Caption', 'Photo'),
                ('{#X360ID.photos}{category}', '{caption}', '{#Pages(fileId)}{%page}{/}{/X360ID.photos}')])
       + p('End of T3b'))

t3c = (p('T3c: wrapper table, text only', True)
       + table([('Category', 'Caption', 'File Id'),
                ('{#X360ID.photos}{category}', '{caption}', '{fileId}{/X360ID.photos}')])
       + p('Inline loop: {#X360ID.photos}[{category}] {/X360ID.photos}')
       + p('End of T3c'))

t5 = (p('Scalar: [{X360ID.tagApInitials}]') + p('Count: [{X360ID.photosCount}]')
      + p('Loop: {#X360ID.photos}[{category}|{caption}] {/X360ID.photos}'))

t6 = p('HFApp: {Name}') + t5 + table([('Category', 'Caption', 'Photo'),
                                     ('{#X360ID.photos}{category}', '{caption}', '{#Pages(fileId)}{%page}{/}{/X360ID.photos}')])

t7 = (p('HFApp: {Name}')
      + p('{#X360ID.s1On}Slot 1 (should show): {X360ID.s1Cap}{/X360ID.s1On}')
      + '<w:p><w:r><w:t>{#X360ID.s1On}{#Pages(X360ID.s1Img)}{%page}{/}{/X360ID.s1On}</w:t></w:r></w:p>'
      + p('{#X360ID.s2On}Slot 2 SHOULD NOT SHOW {X360ID.s2Cap}{/X360ID.s2On}')
      + p('{^X360ID.s2On}Slot 2 hidden OK{/X360ID.s2On}')
      + p('Empty image key next:')
      + '<w:p><w:r><w:t>{#Pages(X360ID.s3Img)}{%page}{/}</w:t></w:r></w:p>'
      + p('End of T7'))

v2 = p('HFApp: {Name}') + p('V2 Img with doc id, 150x200:') + '<w:p><w:r><w:t>{%Img(X360ID.s1Img, 150, 200)}</w:t></w:r></w:p>' + p('End V2')
v3 = p('HFApp: {Name}') + p('V3 Pages with width arg:') + '<w:p><w:r><w:t>{#Pages(X360ID.s1Img, 150)}{%page}{/}</w:t></w:r></w:p>' + p('End V3')

for name, body in (('T1', t1), ('T2', t2), ('T3', t3), ('T4', t4), ('T3b', t3b), ('T3c', t3c), ('T5', t5), ('T6', t6), ('T7', t7),
                   ('V2', v2), ('V3', v3)):
    fn = os.path.join(OUT, f'GAP_scratch_{name}.docx')
    with zipfile.ZipFile(fn, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('[Content_Types].xml', CT)
        z.writestr('_rels/.rels', RELS)
        z.writestr('word/document.xml', doc(body))
        z.writestr('word/_rels/document.xml.rels', DOCRELS)
        z.writestr('word/styles.xml', STYLES)
    print('wrote', fn)
