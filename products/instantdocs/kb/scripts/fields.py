"""List Conga MERGEFIELDs (with TableStart group) or InstantDocs tags (with loop stack) from a .docx, in document order.
Usage: python fields.py conga|ids file.docx > out.tsv"""
import sys, re, zipfile, html
sys.stdout.reconfigure(encoding='utf-8')
mode, path = sys.argv[1], sys.argv[2]
z = zipfile.ZipFile(path)
parts = ['word/document.xml'] + sorted(n for n in z.namelist() if re.match(r'word/(header|footer)\d*\.xml$', n))
for part in parts:
    x = z.read(part).decode('utf8')
    if mode == 'conga':
        # field codes: fldSimple instr or instrText runs (joined per field)
        codes = []
        for m in re.finditer(r'<w:fldSimple [^>]*w:instr="([^"]*)"|<w:instrText[^>]*>([^<]*)</w:instrText>|<w:fldChar [^>]*w:fldCharType="(begin|end)"', x):
            codes.append(m.groups())
        cur, buf, depth, out = [], '', 0, []
        for simple, instr, fc in codes:
            if simple is not None: out.append(html.unescape(simple))
            elif fc == 'begin': depth += 1; buf = buf if depth > 1 else ''
            elif fc == 'end':
                depth -= 1
                if depth == 0 and buf.strip(): out.append(html.unescape(buf)); buf = ''
            elif instr is not None: buf += instr
        stack = []
        for c in out:
            c = ' '.join(c.split())
            for mf in re.findall(r'MERGEFIELD\s+("?[^"\ ]+"?)((?:\s*\[*#@]\s*"?[^\\"]*"?)*)', c):
                name = mf[0].strip('"'); sw = mf[1].strip()
                if name.startswith('TableStart:'): stack.append(name[11:]); print(f'{part}\tSTART\t{name[11:]}'); continue
                if name.startswith('TableEnd:'):
                    if stack: stack.pop()
                    print(f'{part}\tEND\t{name[9:]}'); continue
                print(f'{part}\t{"/".join(stack)}\t{name}\t{sw}\t{c[:160] if ("IF" in c or "COMPARE" in c) else ""}')
    else:
        t = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', x)))
        stack = []
        for m in re.finditer(r'\{([#^/]?)([^{}]*)\}', t):
            op, body = m.groups()
            if op in '#^' and op: stack.append(body.strip()); print(f'{part}\t{op}\t{body.strip()}'); continue
            if op == '/':
                if stack: stack.pop()
                continue
            print(f'{part}\t{" > ".join(stack)}\t{body.strip()}')
