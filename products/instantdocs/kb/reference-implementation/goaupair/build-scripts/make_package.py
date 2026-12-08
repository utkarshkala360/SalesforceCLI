r"""Build the "GAP 360 - CCSA Package" template: page 1 = the CCSA cover sheet (Conga CMT-00012, a static PDF placed as
a picture), then the generated CCSA and Host Family Profile PDFs appended in Conga's order.
{Name} is there only because the engine ignores wrapper data in a template without any record field (tested
2 Dec 2026); it is 1 pt white text.
Usage: py make_package.py out.docx"""
import sys, zipfile
OUT = sys.argv[1]
CT = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>')
RELS = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>')
DOCRELS = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
           '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
           '<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>')
STYLES = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:docDefaults><w:rPrDefault><w:rPr>'
          '<w:rFonts w:ascii="Arial" w:hAnsi="Arial"/><w:sz w:val="20"/></w:rPr></w:rPrDefault>'
          '<w:pPrDefault><w:pPr><w:spacing w:before="0" w:after="0"/></w:pPr></w:pPrDefault></w:docDefaults>'
          '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style></w:styles>')
TINY = '<w:pPr><w:spacing w:before="0" w:after="0" w:line="20" w:lineRule="exact"/></w:pPr>'
TINY_RUN = '<w:rPr><w:color w:val="FFFFFF"/><w:sz w:val="2"/></w:rPr>'


def para(text, tiny=False, center=False):
    ppr = TINY if tiny else ('<w:pPr><w:jc w:val="center"/></w:pPr>' if center else '')
    rpr = TINY_RUN if tiny else ''
    return f'<w:p>{ppr}<w:r>{rpr}<w:t xml:space="preserve">{text}</w:t></w:r></w:p>'


# Letter page, 0.25 in margins; cover picture 720 px (7.5 in) wide leaves room for the three 1 pt lines below it.
body = (para('{#Pages(X360ID.coverSheet, 720)}{%page}{/}', center=True)
        + para('{Name}', tiny=True)
        + para('{:appendPdf X360ID.ccsaDoc}', tiny=True)
        + para('{:appendPdf X360ID.hfpDoc}', tiny=True)
        + '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/>'
          '<w:pgMar w:top="360" w:right="360" w:bottom="360" w:left="360" w:header="0" w:footer="0" w:gutter="0"/></w:sectPr>')
doc = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
       '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>' + body + '</w:body></w:document>')
with zipfile.ZipFile(OUT, 'w', zipfile.ZIP_DEFLATED) as z:
    z.writestr('[Content_Types].xml', CT); z.writestr('_rels/.rels', RELS)
    z.writestr('word/document.xml', doc); z.writestr('word/_rels/document.xml.rels', DOCRELS); z.writestr('word/styles.xml', STYLES)
print('wrote', OUT)
