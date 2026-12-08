"""Count Conga tags ({{FIELD}} text tags and MERGEFIELD codes) in Word templates.
Usage: py count_tags.py file.docx [...]"""
import sys, re, zipfile, os
sys.stdout.reconfigure(encoding='utf-8')
for fn in sys.argv[1:]:
    z = zipfile.ZipFile(fn)
    text, codes, tables = '', [], 0
    for p in z.namelist():
        if re.match(r'word/(document|header\d*|footer\d*)\.xml$', p):
            x = z.read(p).decode('utf8')
            text += ''.join(re.findall(r'<w:t[^>]*>([^<]*)</w:t>', x)) + '\n'
            codes += re.findall(r'<w:instrText[^>]*>([^<]*)</w:instrText>', x)
            codes += re.findall(r'w:instr="([^"]*)"', x)
            tables += x.count('<w:tbl>')
    instr = ' '.join(codes)
    mf = re.findall(r'MERGEFIELD\s+"?([^\s"\\]+)', instr)
    tags = [t.strip() for t in re.findall(r'\{\{([^}]*)\}\}', text)]
    allf = tags + mf
    special = sorted({t for t in allf if ':' in t or t.startswith('Table')})
    plain = sorted({t for t in allf if t not in special})
    adobe = [t for t in allf if '_es_' in t]
    print(f'\n## {os.path.basename(fn)} | text tags {len(tags)} | MERGEFIELDs {len(mf)} | Adobe {len(adobe)} | tables {tables}')
    print('  special:', special)
    print('  fields :', plain)
