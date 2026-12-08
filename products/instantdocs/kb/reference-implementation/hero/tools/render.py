"""Render PDF pages to PNG with PyMuPDF.  Usage: python render.py file.pdf outprefix [zoom] [pages e.g. 1-3,5]"""
import sys
import pymupdf
pdf, prefix = sys.argv[1], sys.argv[2]
zoom = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
doc = pymupdf.open(pdf)
want = None
if len(sys.argv) > 4:
    want = set()
    for part in sys.argv[4].split(','):
        a, _, b = part.partition('-')
        want.update(range(int(a), int(b or a) + 1))
for i, page in enumerate(doc, 1):
    if want and i not in want:
        continue
    page.get_pixmap(matrix=pymupdf.Matrix(zoom, zoom)).save(f'{prefix}_p{i:02d}.png')
print(len(doc), 'pages')
