r"""Convert a run-merged Conga Word template (built for Go Au Pair; generic with --prefix/--lookups/--parent) into a 360 InstantDocs (x360dc) template.

  {{HFAPP_FIELD}}              -> {Field__c} on the base object (HFApp__c), lookups mapped in LOOKUPS, unknown -> ''
  {{TableStart:Alias}}...      -> {#X360ID.<alias>} ... {/X360ID.<alias>}  (rows come from the Conga report, run in Apex)
  tag inside a table block     -> {<sanitized column label>}
  single-row aliases (SCALAR)  -> {X360ID.<alias>_<key>} and the TableStart/End markers are dropped
  {{TableHide:Alias}}          -> marker removed; the Word table holding it is wrapped in {#X360ID.<alias>Has}...{/}
  Adobe Sign tags (_es_)       -> {X360ID.es_<n>}; the original text is written to <out>.adobe.json for the Apex wrapper
  options: --cover   prepend a cover page {#Pages(X360ID.coverSheet)}{%page}{/} in its own narrow-margin section
           --append  add {:appendPdf X360ID.<key>} at the very end

Usage: py conga2idocs.py in_merged.docx out.docx HFApp_describe.json [--cover] [--append KEY] [--blank TAG ...]"""
import sys, re, json, zipfile, copy, argparse
from lxml import etree
sys.stdout.reconfigure(encoding='utf-8')
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
q = lambda n: f'{{{W}}}{n}'

ap = argparse.ArgumentParser()
ap.add_argument('src'); ap.add_argument('dst'); ap.add_argument('describe')
ap.add_argument('--prefix', default='HFAPP_')
ap.add_argument('--cover', action='store_true')
ap.add_argument('--append')
ap.add_argument('--scalar', nargs='*', default=['AccountInfo'])
ap.add_argument('--blank', nargs='*', default=['Column1'])
ap.add_argument('--fixed-filename', default='')
ap.add_argument('--parent', nargs='*', default=[], help="PREFIX=RelPath:describe.json, e.g. ACCOUNT_=Account:Account.json")
ap.add_argument('--lookups', default='', help='JSON {"CONGA_TAG": "Rel__r.Field"} for tags the describe cannot resolve')
ap.add_argument('--anchor', default='', help='record field added as hidden text when the template uses none (engine needs one)')
a = ap.parse_args()

LOOKUPS = {'ACCOUNT_NAME': 'Account__r.Name', 'PREF_ARV_AIRPORT_LU_NAME': 'Pref_Arv_Airport_LU__r.Name'}   # Go Au Pair defaults
if a.lookups:
    LOOKUPS = json.load(open(a.lookups, encoding='utf-8'))
desc = json.load(open(a.describe, encoding='utf-8-sig'))['result']
fields = {re.sub(r'__c$', '', f['name'], flags=re.I).upper(): f['name'] for f in desc['fields']}


def resolver(d, path):
    '''Conga master/parent tag name (upper, no prefix) -> ('field', 'Path.Api') | ('date', key) | None.'''
    byname = {re.sub(r'__c$', '', x['name'], flags=re.I).upper(): x for x in d['fields']}

    def res(name):
        f = byname.get(name)
        if f is None and name.endswith('_NAME'):                       # Lookup_NAME -> Lookup__r.Name
            ref = byname.get(name[:-5])
            if ref is not None and ref.get('relationshipName'):
                return ('field', path + ref['relationshipName'] + '.Name')
        if f is None:
            return None
        if f['type'] in ('date', 'datetime'):                           # Conga prints dates as M/d/yyyy h:mm:ss a
            return ('date', 'd_' + san(path + f['name']))
        return ('field', path + f['name'])
    return res


def san(s):
    return re.sub(r'[^a-z0-9]+', '_', s.lower()).strip('_')


adobe, report = {}, {'base': set(), 'unknown': set(), 'loops': {}, 'scalar': set(), 'hide': set(), 'blank': set(),
                     'dates': set()}
BASE = resolver(desc, '')
PARENTS = []
for spec in a.parent:
    pre, rest = spec.split('=', 1)
    rel, dfile = rest.split(':', 1)
    PARENTS.append((pre.upper(), resolver(json.load(open(dfile, encoding='utf-8-sig'))['result'], rel + '.')))


def join_split_tags(root):
    """A {{tag}} spread over several runs (different formatting) is moved whole into its first run."""
    n = 0
    for p in root.iter(q('p')):
        ts = [t for t in p.iter(q('t'))]
        if not ts:
            continue
        text = ''.join(t.text or '' for t in ts)
        if '{{' not in text:
            continue
        bounds, off = [], 0
        for t in ts:
            bounds.append((off, off + len(t.text or ''))); off += len(t.text or '')
        for m in reversed(list(re.finditer(r'\{\{[^}]*\}\}', text))):
            s, e = m.start(), m.end()
            first = next(i for i, (a0, b0) in enumerate(bounds) if a0 <= s < b0)
            last = next(i for i, (a0, b0) in enumerate(bounds) if a0 < e <= b0)
            if first == last:
                continue
            n += 1
            for i in range(first, last + 1):
                a0, b0 = bounds[i]
                tx = ts[i].text or ''
                if i == first:
                    ts[i].text = tx[:s - a0] + m.group(0)
                elif i == last:
                    ts[i].text = tx[e - a0:]
                else:
                    ts[i].text = ''
                ts[i].set('{http://www.w3.org/XML/1998/namespace}space', 'preserve')
            # recompute bounds after the edit
            text = ''.join(t.text or '' for t in ts)
            bounds, off = [], 0
            for t in ts:
                bounds.append((off, off + len(t.text or ''))); off += len(t.text or '')
    return n


FIELD_TEXT = {}          # filled from --fixed-filename; DATE -> {X360ID.today}


def replace_fields(root):
    """Word DATE / FILENAME fields -> plain text (InstantDocs does not refresh them; Conga's engine did)."""
    n = 0
    for fs in list(root.iter(q('fldSimple'))):
        full = fs.get(q('instr')) or ''
        instr = full.strip().split(' ')[0].upper()
        if instr == 'MERGEFIELD':
            parts_ = full.strip().split()
            fname = parts_[1].strip('"') if len(parts_) > 1 else ''
            r = copy.deepcopy(fs.find(q('r'))) if fs.find(q('r')) is not None else etree.Element(q('r'))
            for t in r.findall(q('t')):
                r.remove(t)
            t = etree.SubElement(r, q('t')); t.text = '{{' + fname + '}}'
            fs.addprevious(r); fs.getparent().remove(fs); n += 1
            continue
        if instr in ('DATE', 'FILENAME'):
            if instr == 'DATE' and 'h:mm' in full:
                instr = 'DATETIME'
            elif instr == 'DATE' and 'MMMM' in full:
                instr = 'DATELONG'
            elif instr == 'DATE' and 'MMM-yy' in full:
                instr = 'DATEMY'
            r = copy.deepcopy(fs.find(q('r'))) if fs.find(q('r')) is not None else etree.Element(q('r'))
            for t in r.findall(q('t')):
                r.remove(t)
            t = etree.SubElement(r, q('t')); t.text = FIELD_TEXT[instr]
            fs.addprevious(r); fs.getparent().remove(fs); n += 1
    for p in root.iter(q('p')):
        runs = list(p.iter(q('r')))
        i = 0
        while i < len(runs):
            fc = runs[i].find(q('fldChar'))
            if fc is None or fc.get(q('fldCharType')) != 'begin':
                i += 1; continue
            j, instr, sep = i + 1, '', None
            while j < len(runs):
                it = runs[j].find(q('instrText'))
                if it is not None:
                    instr += it.text or ''
                c = runs[j].find(q('fldChar'))
                if c is not None and c.get(q('fldCharType')) == 'separate':
                    sep = j
                if c is not None and c.get(q('fldCharType')) == 'end':
                    break
                j += 1
            kind = instr.strip().split(' ')[0].upper() if instr.strip() else ''
            if kind == 'MERGEFIELD' and j < len(runs):                    # Word mail-merge field -> Conga text tag
                parts_ = instr.strip().split()
                fname = parts_[1].strip('"') if len(parts_) > 1 else ''
                keep = runs[sep + 1] if sep is not None and sep + 1 < j else runs[i]
                new = copy.deepcopy(keep)
                for ch in list(new):
                    if etree.QName(ch).localname != 'rPr':
                        new.remove(ch)
                t = etree.SubElement(new, q('t')); t.text = '{{' + fname + '}}'
                runs[i].addprevious(new)
                for k in range(i, j + 1):
                    if runs[k].getparent() is not None:
                        runs[k].getparent().remove(runs[k])
                n += 1
                runs = list(p.iter(q('r')))
                continue
            if kind == 'DATE' and 'MMMM' in instr:
                kind = 'DATELONG'
            elif kind == 'DATE' and 'MMM-yy' in instr:
                kind = 'DATEMY'
            if kind == 'DATE' and 'h:mm' in instr:
                kind = 'DATETIME'
            if kind in ('DATE', 'DATETIME', 'DATELONG', 'DATEMY', 'FILENAME') and j < len(runs):
                keep = runs[sep + 1] if sep is not None and sep + 1 < j else runs[i]
                new = copy.deepcopy(keep)
                for ch in list(new):
                    if etree.QName(ch).localname != 'rPr':
                        new.remove(ch)
                t = etree.SubElement(new, q('t')); t.text = FIELD_TEXT[kind]
                runs[i].addprevious(new)
                for k in range(i, j + 1):
                    if runs[k].getparent() is not None:
                        runs[k].getparent().remove(runs[k])
                n += 1
                runs = list(p.iter(q('r')))
                continue
            i = j + 1
    return n


def convert_part(xml):
    root = etree.fromstring(xml)
    report['joined'] = report.get('joined', 0) + join_split_tags(root)
    report['fields'] = report.get('fields', 0) + replace_fields(root)
    alias = None
    hide_tables = []
    for t in list(root.iter(q('t'))):
        txt = t.text or ''
        if '{{' not in txt:
            continue
        out, pos = [], 0
        for m in re.finditer(r'\{\{([^}]*)\}\}', txt):
            out.append(txt[pos:m.start()]); pos = m.end()
            tag = m.group(1).strip()
            if '_es_' in tag:                                            # Adobe Sign text tag
                key = 'es_' + san(tag)[:60]
                adobe[key] = m.group(0)
                out.append('{X360ID.' + key + '}')
            elif tag.startswith('TableStart:'):
                alias = tag[11:]
                if alias not in a.scalar:
                    out.append('{#X360ID.' + alias + '}')
                    report['loops'].setdefault(alias, set())
            elif tag.startswith('TableEnd:'):
                if alias not in a.scalar:
                    out.append('{/X360ID.' + alias + '}')
                alias = None
            elif tag.startswith('TableHide:'):
                tbl = next((x for x in t.iterancestors() if x.tag == q('tbl')), None)
                if tbl is not None:
                    hide_tables.append((tbl, tag[10:]))
                    report['hide'].add(tag[10:])
            elif tag.startswith('CHECKBOX:'):                             # Conga checkbox -> ☒/☐ from Apex
                k = san(tag[9:]) + '_box'
                if alias and alias not in a.scalar:
                    out.append('{' + k + '}'); report['loops'][alias].add(k)
                else:
                    out.append('{X360ID.' + k + '}'); report['scalar'].add(k)
            elif tag in a.blank:
                report['blank'].add(tag)
            elif alias and alias in a.scalar:
                out.append('{X360ID.' + alias + '_' + san(tag) + '}'); report['scalar'].add(f'{alias}_{san(tag)}')
            elif alias:
                out.append('{' + san(tag) + '}'); report['loops'][alias].add(san(tag))
            elif tag.upper() == 'TODAY':                                  # Conga TODAY -> "June 17, 2026"
                out.append('{X360ID.todayLong}')
            elif any(tag.upper().startswith(pp) for pp, _ in PARENTS):
                pp, res = next((pp, r_) for pp, r_ in PARENTS if tag.upper().startswith(pp))
                hit = res(tag[len(pp):].upper())
                if hit is None:
                    report['unknown'].add(tag)
                elif hit[0] == 'date':
                    out.append('{X360ID.' + hit[1] + '}'); report['dates'].add(hit[1])
                else:
                    out.append('{' + hit[1] + '}'); report['base'].add(hit[1])
            elif tag.upper().startswith(a.prefix):
                name = tag[len(a.prefix):].upper()
                hit = ('field', LOOKUPS[name]) if name in LOOKUPS else BASE(name)
                if hit is None:
                    report['unknown'].add(tag)
                elif hit[0] == 'date':
                    out.append('{X360ID.' + hit[1] + '}'); report['dates'].add(hit[1])
                else:
                    out.append('{' + hit[1] + '}'); report['base'].add(hit[1])
            else:
                report['unknown'].add(tag)
        out.append(txt[pos:])
        t.text = ''.join(out)
        t.set('{http://www.w3.org/XML/1998/namespace}space', 'preserve')
    for tbl, name in hide_tables:                                         # wrap whole table in a section
        for where, mark in (('before', '{#X360ID.' + name + 'Has}'), ('after', '{/X360ID.' + name + 'Has}')):
            p = etree.Element(q('p')); r = etree.SubElement(p, q('r')); tt = etree.SubElement(r, q('t')); tt.text = mark
            (tbl.addprevious if where == 'before' else tbl.addnext)(p)
    return root


FIELD_TEXT.update({'DATE': '{X360ID.today}', 'DATETIME': '{X360ID.nowStamp}', 'DATELONG': '{X360ID.todayLong}', 'DATEMY': '{X360ID.monthYear}',
                   'FILENAME': a.fixed_filename})
zin = zipfile.ZipFile(a.src)
parts = {}
for n in zin.namelist():
    if re.match(r'word/(document|header\d*|footer\d*)\.xml$', n):
        parts[n] = convert_part(zin.read(n))

body = parts['word/document.xml'].find(q('body'))
if a.cover:
    final = body.find(q('sectPr'))
    first_sect = next((p.find(q('pPr')).find(q('sectPr')) for p in body.iter(q('p'))
                       if p.find(q('pPr')) is not None and p.find(q('pPr')).find(q('sectPr')) is not None), final)
    sp = copy.deepcopy(first_sect)
    for ch in list(sp):                       # cover section: no headers/footers, no title page, narrow margins
        if etree.QName(ch).localname in ('headerReference', 'footerReference', 'titlePg', 'pgNumType'):
            sp.remove(ch)
    mar = sp.find(q('pgMar'))
    if mar is not None:
        for k in ('top', 'bottom', 'left', 'right'):
            mar.set(q(k), '360')
        for k in ('header', 'footer'):
            mar.set(q(k), '0')
    tp = etree.Element(q('type')); tp.set(q('val'), 'nextPage'); sp.insert(0, tp)
    p1 = etree.Element(q('p')); pp = etree.SubElement(p1, q('pPr')); jc = etree.SubElement(pp, q('jc')); jc.set(q('val'), 'center')
    r = etree.SubElement(p1, q('r')); tt = etree.SubElement(r, q('t')); tt.text = '{#Pages(X360ID.coverSheet)}{%page}{/}'
    p2 = etree.Element(q('p')); pp2 = etree.SubElement(p2, q('pPr')); pp2.append(sp)
    body.insert(0, p2); body.insert(0, p1)
if a.anchor and not report['base']:
    # hidden 1 pt white run at the end of the first paragraph that has text: adds no line, no page, and does not
    # disturb floating tables (a separate paragraph pushed the label table to page 2 / added a blank last page)
    # must sit OUTSIDE every loop (inside a loop the engine ignores the wrapper data): use the last top-level
    # paragraph (Word always keeps one after a final table), else add one
    tops = [el for el in body if el.tag == q('p')]
    host = tops[-1] if tops else body.find(q('sectPr')).addprevious(etree.Element(q('p'))) or [el for el in body if el.tag == q('p')][-1]
    r = etree.SubElement(host, q('r'))
    r.append(etree.fromstring(f'<w:rPr xmlns:w="{W}"><w:color w:val="FFFFFF"/><w:sz w:val="2"/></w:rPr>'))
    tt = etree.SubElement(r, q('t')); tt.text = '{' + a.anchor + '}'
    report['base'].add(a.anchor + ' (hidden anchor)')
if a.append:
    p = etree.Element(q('p')); r = etree.SubElement(p, q('r')); tt = etree.SubElement(r, q('t'))
    tt.text = '{:appendPdf X360ID.' + a.append + '}'
    body.find(q('sectPr')).addprevious(p)

with zipfile.ZipFile(a.dst, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        data = (etree.tostring(parts[item.filename], xml_declaration=True, encoding='UTF-8', standalone=True)
                if item.filename in parts else zin.read(item.filename))
        zout.writestr(item, data)
json.dump(adobe, open(a.dst + '.adobe.json', 'w', encoding='utf-8'), indent=1)
rep = {k: (sorted(v) if isinstance(v, set) else {kk: sorted(vv) for kk, vv in v.items()} if isinstance(v, dict) else v)
       for k, v in report.items()}
print(f"joined split tags: {report.get('joined', 0)} | DATE/FILENAME fields replaced: {report.get('fields', 0)}")
json.dump(rep, open(a.dst + '.map.json', 'w', encoding='utf-8'), indent=1)
print(f"base fields {len(report['base'])} | loops { {k: len(v) for k, v in report['loops'].items()} } | scalars {len(report['scalar'])}"
      f" | dates {sorted(report['dates'])} | hide {sorted(report['hide'])} | adobe {len(adobe)} | blank {sorted(report['blank'])}"
      f" | UNKNOWN {sorted(report['unknown'])}")
left = [n for n, r in parts.items() if '{{' in ''.join(t.text or '' for t in r.iter(q('t')))]
print('parts still containing {{ :', left)
