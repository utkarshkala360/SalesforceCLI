r"""Word-level diff of two PDFs page by page (ours vs Conga).  Usage: py cmp_pdf.py ours.pdf conga.pdf [conga_first_page]
Prints, per page pair, the words only in Conga (-) and only in ours (+)."""
import sys, difflib, re
import pymupdf
sys.stdout.reconfigure(encoding='utf-8')
ours, conga = pymupdf.open(sys.argv[1]), pymupdf.open(sys.argv[2])
off = int(sys.argv[3]) - 1 if len(sys.argv) > 3 else 0
total = 0
for i in range(len(ours)):
    j = i + off
    if j >= len(conga):
        print(f'page {i + 1}: no Conga page'); continue
    a = re.findall(r'\S+', conga[j].get_text())
    b = re.findall(r'\S+', ours[i].get_text())
    sm = difflib.SequenceMatcher(None, a, b, autojunk=False)
    diffs = [(op, ' '.join(a[i1:i2]), ' '.join(b[j1:j2])) for op, i1, i2, j1, j2 in sm.get_opcodes() if op != 'equal']
    total += len(diffs)
    print(f'\n=== ours p{i + 1} vs Conga p{j + 1}: similarity {sm.ratio():.3f}, {len(diffs)} differences')
    for op, x, y in diffs[:25]:
        print(f'   - {x[:140]!r}\n   + {y[:140]!r}')
print('\nTOTAL differences', total)
