"""Static text diff: Conga template vs InstantDocs template, with merge fields / tags removed.
Usage: python static_diff.py conga.docx ids.docx"""
import sys, re, zipfile, html, difflib
sys.stdout.reconfigure(encoding='utf-8')
def text(p, conga):
    z = zipfile.ZipFile(p); out = []
    for n in ['word/document.xml'] + sorted(n for n in z.namelist() if re.match(r'word/(header|footer)\d*\.xml$', n)):
        x = z.read(n).decode('utf8')
        x = re.sub(r'<w:p[ >]', '\n\\g<0>', x)
        if conga:   # drop field results between separate and end (show only literal text)
            x = re.sub(r'<w:instrText[^>]*>[^<]*</w:instrText>', '', x)
        t = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>|(\n)', x) and
              [a or b for a, b in re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>|(\n)', x)]))
        out.append(t)
    t = '\n'.join(out)
    t = re.sub(r'«[^»]*»|{{[^{}]*}}', ' ', t) if conga else re.sub(r'\{[^{}]*\}', ' ', t)
    return t
a, b = text(sys.argv[1], True), text(sys.argv[2], False)
norm = lambda s: re.sub(r'[ \t ]+', ' ', s)
A = [w for w in re.split(r'\s+', norm(a)) if w]; B = [w for w in re.split(r'\s+', norm(b)) if w]
sm = difflib.SequenceMatcher(None, A, B, autojunk=False)
print(f'words conga={len(A)} ids={len(B)} ratio={sm.ratio():.3f}')
for op, i1, i2, j1, j2 in sm.get_opcodes():
    if op == 'equal': continue
    ctx = ' '.join(A[max(0, i1-6):i1])
    print(f'--- {op} @ "...{ctx}"\n   CONGA: {" ".join(A[i1:i2])[:400]}\n   IDS  : {" ".join(B[j1:j2])[:400]}')
