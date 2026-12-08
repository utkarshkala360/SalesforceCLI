"""Check every test-matrix PDF against Salesforce data (Opportunity fields + LAPAppFormEntityDataSet output).
Usage: python check_matrix.py  (run from the review folder)"""
import json, re, glob, sys
import pymupdf
sys.stdout.reconfigure(encoding='utf-8')
TM = 'test_matrix/'
runs = [l.split() for l in open(TM + 'runs.txt', encoding='utf-8') if l.strip()]
opps = {r['Id']: r for r in json.load(open(TM + 'opps.json', encoding='utf-8'))['result']['records']}
norm = lambda s: ' '.join(str(s).split())
SECT = [('coAppCorp', r'CO-APPLICANT \(NON-INDIVIDUALS\)', 'Co-Applicant'),
        ('guarantorCorp', r'GUARANTOR \(NON-INDIVIDUALS\)', 'Guarantor'),
        ('coAppInd', r'CO-APPLICANTS \(INDIVIDUALS\)', 'Co-Applicant'),
        ('guarantorInd', r'GUARANTOR\s*\(INDIVIDUALS\)', 'Guarantor'),
        ('collaterals', r'COLLATERAL OFFERED', None),
        ('end', r'DOCUMENTS SUBMITTED', None)]
total_fail = 0
for run in runs:
    tag, oid, tpl = run[0], run[1], run[2]
    status = ' '.join(run[3:])
    res, fails = [], []
    pdfs = sorted(glob.glob(f'generated/TM_{tag}_DocGen-*.pdf'))
    if 'Completed' not in status or not pdfs:
        print(f'{tag} {oid}: GENERATION {status}  -> FAIL'); total_fail += 1; continue
    doc = pymupdf.open(pdfs[-1])
    pages = [p.get_text() for p in doc]
    text = norm(' '.join(pages))
    up = text.upper()
    w = json.load(open(TM + f'wrap_{oid}.json', encoding='utf-8'))
    o = opps[oid]
    # 1 leftovers
    for bad in ['{', '}', ' null', 'undefined', 'NaN', '[object', '«', '00:00:00']:
        if bad in text:
            i = text.find(bad); fails.append(f'leftover {bad!r}: ...{text[max(0, i-40):i+40]}...')
    # 2 application number
    an = o.get('Application_Number_Text__c')
    if an:
        c = up.count(an.upper())
        (res if c >= 2 else fails).append(f'Application No {an} x{c}')
    # 3 applicant name
    nm = o.get('AccountName__c') or o['Account']['Name']
    (res if norm(nm).upper() in up else fails).append(f'applicant {norm(nm)!r}')
    pan = (o['Account'] or {}).get('PAN__c')
    if pan:
        (res if pan.upper() in up else fails).append(f'PAN {pan}')
    # 4 sections
    heads = []
    for key, rx, label in SECT:
        m = re.search(rx, up)
        heads.append((key, m.start() if m else None, label))
    for k, (key, pos, label) in enumerate(heads[:-1]):
        if pos is None:
            fails.append(f'section {key} heading missing'); continue
        nxt = next((h[1] for h in heads[k + 1:] if h[1] is not None), len(up))
        seg = up[pos:nxt]
        rows = w.get('X360ID.' + key, [])
        if label:
            nums = sorted(set(int(x) for x in re.findall(label.upper() + r'\s*(\d+)\s*\*', seg)))
            want = list(range(1, max(len(rows), 1) + 1))
            (res if nums == want else fails).append(f'{key}: {len(rows)} rows, labels {nums} (want {want})')
            for r in rows:
                nmv = norm(r.get('name') or r.get('gcaName') or '').upper()
                if nmv:
                    (res if nmv in seg else fails).append(f'{key} name {nmv!r}')
            if not rows:
                (res if ('ADDRESS' in seg or 'TITLE' in seg) else fails).append(f'{key}: blank form printed')
        else:   # collaterals: text boxes are extracted before the heading, so check the whole document
            for r in rows:
                for f in ('ownerName', 'estimatedMarketValue', 'propertyAddress'):
                    v = norm(r.get(f, '')).upper()
                    if v:
                        (res if v in up else fails).append(f'collateral {f} {v[:40]!r}')
        if key == 'guarantorInd':
            for r in rows:
                g = norm(r.get('gcaName', '')).upper()
                if g:
                    (res if g in seg else fails).append(f'guarantorInd printed name (Name__c) {g!r}')
    # 5 facility amount
    for f in (o.get('Credit_Facilities__r') or {}).get('records', []):
        amt = f.get('Required_Loan_Amount__c')
        if amt is not None:
            s = str(int(amt)) if float(amt).is_integer() else str(amt)
            (res if s in text else fails).append(f'facility amount {s}')
    blank_pages = [i + 1 for i, p in enumerate(pages) if len(p.split()) <= 2]
    print(f'{tag} {oid} {status.split()[0]} pages={len(pages)} blank={blank_pages}: {len(res)} ok, {len(fails)} FAIL')
    for f in fails:
        print('     FAIL', f)
    total_fail += len(fails)
print('TOTAL FAILS', total_fail)
