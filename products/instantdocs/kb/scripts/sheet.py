"""Contact sheet: all pages of one or more PDFs as thumbnails, one PDF per row.
Usage: python sheet.py out.png zoom a.pdf [b.pdf ...]"""
import sys
import pymupdf
out, zoom, pdfs = sys.argv[1], float(sys.argv[2]), sys.argv[3:]
rows = []
for p in pdfs:
    doc = pymupdf.open(p)
    rows.append([pg.get_pixmap(matrix=pymupdf.Matrix(zoom, zoom)) for pg in doc])
w = max(px.width for r in rows for px in r)
h = max(px.height for r in rows for px in r)
cols = max(len(r) for r in rows)
sheet = pymupdf.Pixmap(pymupdf.csRGB, pymupdf.IRect(0, 0, cols * (w + 6), len(rows) * (h + 6)), False)
sheet.clear_with(200)
for ri, r in enumerate(rows):
    for ci, px in enumerate(r):
        if px.alpha:
            px = pymupdf.Pixmap(px, 0)
        px.set_origin(ci * (w + 6), ri * (h + 6))
        sheet.copy(px, px.irect)
sheet.save(out)
print(out, sheet.width, 'x', sheet.height)
