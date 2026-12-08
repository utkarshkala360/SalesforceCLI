"""Word-level diff of two PDFs' text (Conga vs InstantDocs). Usage: python pdfdiff.py conga.pdf ids.pdf [context]"""
import sys, re, subprocess, difflib
sys.stdout.reconfigure(encoding='utf-8')
def words(p):
    t = subprocess.run(['pdftotext', p, '-'], capture_output=True).stdout.decode('utf-8', 'replace')
    pages = t.count('\f') + (0 if t.endswith('\f') else 1)
    t = t.replace('’', "'").replace('‘', "'").replace('“', '"').replace('”', '"').replace(' ', ' ')
    return [w for w in re.split(r'\s+', t) if w], pages
A, pa = words(sys.argv[1]); B, pb = words(sys.argv[2])
ctx = int(sys.argv[3]) if len(sys.argv) > 3 else 6
sm = difflib.SequenceMatcher(None, A, B, autojunk=False)
ops = [o for o in sm.get_opcodes() if o[0] != 'equal']
print(f'pages conga={pa} ids={pb}  words conga={len(A)} ids={len(B)}  ratio={sm.ratio():.4f}  diffs={len(ops)}')
for op, i1, i2, j1, j2 in ops:
    print(f'--- {op} after "…{" ".join(A[max(0,i1-ctx):i1])}"\n    CONGA: {" ".join(A[i1:i2])[:500]}\n    IDS  : {" ".join(B[j1:j2])[:500]}')
