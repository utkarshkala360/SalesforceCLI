r"""List every Conga {{TAG}} in a (run-merged) template with its part, enclosing Conga table block and whether the
block's TableStart/TableEnd sit in one table row (Conga repeats that row) or elsewhere.
Usage: py analyze_conga.py file.docx"""
import sys, re, zipfile, collections
from lxml import etree
sys.stdout.reconfigure(encoding='utf-8')
W = '{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
z = zipfile.ZipFile(sys.argv[1])
parts = ['word/document.xml'] + sorted(n for n in z.namelist() if re.match(r'word/(header|footer)\d*\.xml$', n))
blocks = collections.OrderedDict()
for part in parts:
    root = etree.fromstring(z.read(part))
    stack = []
    for t in root.iter(W + 't'):
        for m in re.finditer(r'\{\{([^}]*)\}\}', t.text or ''):
            tag = m.group(1).strip()
            tr = next((a for a in t.iterancestors() if a.tag == W + 'tr'), None)
            in_tbl = tr is not None
            if tag.startswith('TableStart:'):
                stack.append((tag[11:], tr))
                blocks.setdefault((part, tag[11:]), {'start_row': tr is not None, 'tags': [], 'same_row': None})
                continue
            if tag.startswith('TableEnd:'):
                name = tag[9:]
                if stack and stack[-1][0] == name:
                    _, str_ = stack.pop()
                    blocks[(part, name)]['same_row'] = (str_ is not None and str_ is tr)
                continue
            key = (part, stack[-1][0]) if stack else (part, None)
            blocks.setdefault(key, {'start_row': None, 'tags': [], 'same_row': None})['tags'].append(tag)
for (part, name), b in blocks.items():
    uniq = list(dict.fromkeys(b['tags']))
    kind = 'TOP' if name is None else f"TABLE {name} (start in row: {b['start_row']}, start/end same row: {b['same_row']})"
    print(f'\n## {part} :: {kind} :: {len(b["tags"])} tags, {len(uniq)} unique')
    print('   ', uniq)
