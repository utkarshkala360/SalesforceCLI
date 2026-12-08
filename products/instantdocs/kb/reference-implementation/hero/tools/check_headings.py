"""Flag any section heading that is the last thing on its page (its block starts on the next page).
Usage: python check_headings.py file.pdf [...]"""
import sys, re
import pymupdf
sys.stdout.reconfigure(encoding='utf-8')
HEAD = re.compile(r'^\s*[A-I]\.?\)\s*(SOURCING|FINANCE|APPLICANT|CO-APPLICANT|GUARANTOR|COLLATERAL|DOCUMENTS)|^\s*(VERNACULAR )?DECLARATION:')
bad_total = 0
for f in sys.argv[1:]:
    d = pymupdf.open(f)
    bad = []
    for i, p in enumerate(d):
        lines = []
        for b in p.get_text('dict')['blocks']:
            for l in b.get('lines', []):
                t = ''.join(s['text'] for s in l['spans']).strip()
                if t:
                    lines.append((l['bbox'][1], t))
        lines.sort()
        body = [t for y, t in lines if y < p.rect.height * 0.92 and t != 'LAP_VER_2.0_0226']
        if body and HEAD.search(body[-1]):
            bad.append((i + 1, body[-1][:40]))
    bad_total += len(bad)
    print(f.split('/')[-1], len(d), 'pages; orphan headings:', bad or 'none')
print('TOTAL orphan headings', bad_total)
