"""Conga {{FIELD}} text tags with TableStart/TableEnd context. Usage: python conga_text_fields.py file.docx"""
import sys, re, zipfile, html
sys.stdout.reconfigure(encoding='utf-8')
z = zipfile.ZipFile(sys.argv[1])
for part in ['word/document.xml'] + sorted(n for n in z.namelist() if re.match(r'word/(header|footer)\d*\.xml$', n)):
    t = html.unescape(''.join(re.findall(r'<w:t(?: [^>]*)?>([^<]*)</w:t>', z.read(part).decode('utf8'))))
    stack = []
    for m in re.finditer(r'\{\{([^{}]*)\}\}|«([^»]*)»', t):
        f = (m.group(1) or m.group(2) or '').strip()
        if f.startswith('TableStart:'): stack.append(f[11:]); continue
        if f.startswith('TableEnd:'):
            if stack: stack.pop()
            continue
        print(f'{part}\t{"/".join(stack)}\t{f}')
