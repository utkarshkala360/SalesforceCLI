r"""360 InstantDocs (x360dc) helper for the Salesforce CLI - generic version of the Go Au Pair `gapdocs.py`.

Set the org once:   set IDOCS_ORG=<sf alias>          (PowerShell: $env:IDOCS_ORG = '<alias>')
Every WRITE is appended to ./log/actions.log (current folder) with the ids it created or changed, so a clean-up
or a rollback can be done from the log. Template backups are written to ./log/backup_<templateId>_<time>.json.

READ-ONLY
  py idocs.py check                                   -> user, package versions, InstantDocs templates, recent errors
  py idocs.py templates                               -> all x360dc__Template__c (name, object, active, version)
  py idocs.py errors [n]                              -> newest x360dc__Error_Log__c rows (default 5)
  py idocs.py runs [n]                                -> newest x360dc__X360_Document_Manager__c rows (default 10)
  py idocs.py download <ContentVersionId> <out.docx|pdf>

WRITES (only with the user's OK for that action)
  py idocs.py create-template <Name> <SObject> <PDF|DOCX> <DocumentName> [query.soql]   -> template Id (inactive)
  py idocs.py upload <file> <Title> <FirstPublishLocationId>                             -> ContentVersion + ContentDocument Id
  py idocs.py publish <templateId> <file.docx> [query.soql]   -> new active version, activated, bytes verified
  py idocs.py dispatch <templateId> <recordId> <SObject> <PDF|DOCX> <objectFields.json|-> <wrapper.json|-> <outfile>
                                                              -> runs x360dc.DocumentGeneration.dispatch, waits, downloads

Proven behaviour (x360dc 1.28.3, Dec 2026):
  * A template can't be activated before it has an active version: create inactive -> upload -> set version -> IsActive.
  * `sf api request rest --method PATCH` silently changed nothing on x360dc__Template__c in one org (Go Au Pair);
    `sf data update record` works, so publish() uses it and then re-reads the record to prove the change.
  * Activation is reset and generation sticks in Draft until InstantDocs is authorised in the org
    (InstantDocs Setup tab, x360dc__Smart_Docs_Setup). `check` shows the error log entry "Missing Salesforce refresh token".
  * dispatch returns a 15-character job id; the Document Manager stores 18 -> match with LIKE '<15>%'.
"""
import sys, os, json, base64, subprocess, tempfile, time, datetime

ORG = os.environ.get('IDOCS_ORG', '')
SF = os.path.join(os.environ.get('APPDATA', ''), 'npm', 'sf.cmd') if os.name == 'nt' else 'sf'
API = '/services/data/v62.0'
LOG = os.path.join(os.getcwd(), 'log')


def need_org():
    if not ORG:
        raise SystemExit('Set IDOCS_ORG to the sf alias of the org first (e.g. set IDOCS_ORG=ClientQA).')


def log(msg):
    os.makedirs(LOG, exist_ok=True)
    with open(os.path.join(LOG, 'actions.log'), 'a', encoding='utf-8') as f:
        f.write(f'{datetime.datetime.now(datetime.timezone.utc):%Y-%m-%dT%H:%M:%SZ} org={ORG} {msg}\n')


def sf(*args, body=None, raw=False):
    need_org()
    cmd = [SF, *args, '-o', ORG]
    tmp = None
    if body is not None:
        tmp = tempfile.NamedTemporaryFile('w', suffix='.json', delete=False, encoding='utf-8')
        json.dump(body, tmp)
        tmp.close()
        cmd += ['--body', '@' + tmp.name]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8')
    finally:
        if tmp:
            os.unlink(tmp.name)
    if raw:
        return r
    out = r.stdout.strip()
    try:
        return json.loads(out) if out else {}
    except json.JSONDecodeError:
        raise SystemExit(f'sf failed: {" ".join(args[:3])}\n{out[:800]}\n{r.stderr[:800]}')


def rest(path, method='GET', body=None):
    args = ['api', 'request', 'rest', API + path]
    if method != 'GET':
        args += ['--method', method]
    return sf(*args, body=body)


def query(soql, tooling=False):
    args = ['data', 'query', '-q', soql, '--json'] + (['--use-tooling-api'] if tooling else [])
    r = sf(*args)
    if r.get('status') != 0:
        raise SystemExit(f'query failed: {r.get("message")}')
    return r['result']['records']


# ------------------------------------------------------------------ read-only

def check():
    who = sf('org', 'display', '--json').get('result', {})
    print(f"org {who.get('alias') or ORG}: {who.get('instanceUrl')}  user {who.get('username')}")
    for p in query("SELECT SubscriberPackage.NamespacePrefix, SubscriberPackage.Name, SubscriberPackageVersion.MajorVersion, "
                   "SubscriberPackageVersion.MinorVersion, SubscriberPackageVersion.PatchVersion "
                   "FROM InstalledSubscriberPackage", tooling=True):
        sp, v = p['SubscriberPackage'], p['SubscriberPackageVersion']
        if sp.get('NamespacePrefix') in ('x360dc', 'APXTConga4', 'echosign_dev1', 'APXT_Redlining', 'Loop', 'dsfs'):
            print(f"  package {sp['NamespacePrefix']:<14} {sp['Name']} {v['MajorVersion']}.{v['MinorVersion']}.{v['PatchVersion']}")
    templates()
    errors(3)


def templates():
    rows = query('SELECT Id, Name, x360dc__SObject_Name__c, x360dc__IsActive__c, x360dc__Document_Type__c, '
                 'x360dc__Active_Version_Id__c, LastModifiedDate FROM x360dc__Template__c ORDER BY Name')
    print(f'{len(rows)} InstantDocs templates')
    for t in rows:
        print(f"  {t['Id']}  {'ACTIVE ' if t['x360dc__IsActive__c'] else 'inactive'} {t['x360dc__SObject_Name__c']:<28} "
              f"{t['x360dc__Document_Type__c'] or '':<5} {t['Name']}  (version {t['x360dc__Active_Version_Id__c']})")


def errors(n=5):
    rows = query(f'SELECT FIELDS(ALL) FROM x360dc__Error_Log__c ORDER BY CreatedDate DESC LIMIT {int(n)}')
    print(f'{len(rows)} newest InstantDocs error log rows')
    for r in rows:
        txt = {k: v for k, v in r.items() if k.endswith('__c') and v not in (None, '', False)}
        print(f"  {r['CreatedDate']}  {json.dumps(txt, ensure_ascii=False)[:400]}")


def runs(n=10):
    rows = query('SELECT Name, CreatedDate, x360dc__Template__r.Name, x360dc__Parent_Record_Id__c, x360dc__Status__c, '
                 'x360dc__Document_Version_Id__c, x360dc__Fail_Reason__c, x360dc__Batch_Job_Id__c '
                 f'FROM x360dc__X360_Document_Manager__c ORDER BY CreatedDate DESC LIMIT {int(n)}')
    for m in rows:
        print(f"  {m['Name']} {m['CreatedDate'][:19]} {m['x360dc__Status__c']:<10} {(m.get('x360dc__Template__r') or {}).get('Name')} "
              f"record={m['x360dc__Parent_Record_Id__c']} version={m['x360dc__Document_Version_Id__c']} "
              f"{('FAIL: ' + m['x360dc__Fail_Reason__c'][:200]) if m.get('x360dc__Fail_Reason__c') else ''}")


def download_cv(cv, out):
    sf('api', 'request', 'rest', f'{API}/sobjects/ContentVersion/{cv}/VersionData', '--stream-to-file', out, raw=True)
    return os.path.exists(out) and os.path.getsize(out) > 200


# ------------------------------------------------------------------ writes

def create_template(name, sobj, dtype, docname, qfile=None):
    body = {'Name': name, 'x360dc__SObject_Name__c': sobj, 'x360dc__Document_Type__c': dtype,
            'x360dc__Document_Name__c': docname, 'x360dc__IsActive__c': False}   # activated by publish()
    if qfile:
        body['x360dc__Object_Query__c'] = open(qfile, encoding='utf-8').read().strip()
    r = rest('/sobjects/x360dc__Template__c', 'POST', body)
    if not isinstance(r, dict) or not r.get('success'):
        raise SystemExit(f'create failed: {r}')
    log(f'CREATE x360dc__Template__c {r["id"]} name="{name}" sobject={sobj} type={dtype}')
    return r['id']


def upload(path, title, parent, path_on_client=None):
    body = {'Title': title, 'PathOnClient': path_on_client or os.path.basename(path), 'FirstPublishLocationId': parent,
            'VersionData': base64.b64encode(open(path, 'rb').read()).decode()}
    r = rest('/sobjects/ContentVersion', 'POST', body)
    if not r.get('success'):
        raise SystemExit(f'upload failed: {r}')
    cv = r['id']
    doc = query(f"SELECT ContentDocumentId FROM ContentVersion WHERE Id='{cv}'")[0]['ContentDocumentId']
    log(f'UPLOAD ContentVersion {cv} doc {doc} title="{title}" parent={parent} file={os.path.basename(path)}')
    return cv, doc


def publish(tpl, docx, qfile=None):
    before = query(f"SELECT Name, x360dc__Active_Version_Id__c, x360dc__Object_Query__c, x360dc__IsActive__c "
                   f"FROM x360dc__Template__c WHERE Id='{tpl}'")[0]
    os.makedirs(LOG, exist_ok=True)
    json.dump(before, open(os.path.join(LOG, f'backup_{tpl}_{int(time.time())}.json'), 'w', encoding='utf-8'))
    cv, _ = upload(docx, 'UploadedFromWord', tpl, 'WordDoc.docx')     # same Title/PathOnClient as the Word add-in
    vals = f"x360dc__Active_Version_Id__c='{cv}'"
    if qfile:
        q = ' '.join(open(qfile, encoding='utf-8').read().split())     # one line; the CLI value parser needs it
        assert "'" not in q, 'query must not contain single quotes'
        vals += f" x360dc__Object_Query__c='{q}'"
    for v in (vals, 'x360dc__IsActive__c=true'):
        r = sf('data', 'update', 'record', '-s', 'x360dc__Template__c', '-i', tpl, '-v', v, '--json')
        if r.get('status') != 0:
            raise SystemExit(f'update failed: {r.get("message")}')
    chk = query(f"SELECT x360dc__Active_Version_Id__c, x360dc__IsActive__c FROM x360dc__Template__c WHERE Id='{tpl}'")[0]
    assert chk['x360dc__Active_Version_Id__c'] == cv and chk['x360dc__IsActive__c'], \
        f'activation did not stick: {chk} - is InstantDocs authorised (InstantDocs Setup tab)? run: py idocs.py errors'
    v = os.path.join(LOG, f'verify_{cv}.docx')
    download_cv(cv, v)
    same = open(v, 'rb').read() == open(docx, 'rb').read()
    os.unlink(v)
    assert same, 'uploaded bytes differ'
    log(f'PUBLISH {tpl} ({before["Name"]}) active {before["x360dc__Active_Version_Id__c"]} -> {cv} '
        f'file={os.path.basename(docx)} query={"yes" if qfile else "no"}')
    print(f'published {os.path.basename(docx)} -> {tpl} as {cv} (verified)')
    return cv


def apex_str(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'") + "'"


def dispatch(tpl, rec, sobj, dtype, ofile, wfile, out):
    of = open(ofile, encoding='utf-8').read() if ofile != '-' else None
    wf = open(wfile, encoding='utf-8').read() if wfile != '-' else None
    apex = ['Map<String,Object> fm = new Map<String,Object>{',
            f"  'x360dc__Template__c' => {apex_str(tpl)}, 'x360dc__Parent_Record_Id__c' => {apex_str(rec)},",
            f"  'x360dc__Parent_Object_Name__c' => {apex_str(sobj)}, "
            f"'x360dc__Created_From__c' => {apex_str(os.environ.get('CREATED_FROM', 'Detail Page Button'))},",
            f"  'x360dc__Status__c' => 'Draft', 'x360dc__Document_Type__c' => {apex_str(dtype)} }};"]
    if of:
        apex.append(f"fm.put('listOfObjectFields', {apex_str(json.dumps(json.loads(of)))});")
    if wf:
        apex.append(f"fm.put('listOfWrapper', {apex_str(json.dumps(json.loads(wf)))});")
    apex.append("String jobId = x360dc.DocumentGeneration.dispatch(new List<Map<String,Object>>{ fm });")
    apex.append("System.debug('JOBID=' + jobId);")
    f = tempfile.NamedTemporaryFile('w', suffix='.apex', delete=False, encoding='utf-8')
    f.write('\n'.join(apex))
    f.close()
    need_org()
    r = subprocess.run([SF, 'apex', 'run', '-o', ORG, '-f', f.name, '--json'], capture_output=True, text=True, encoding='utf-8')
    os.unlink(f.name)
    res = json.loads(r.stdout)['result']
    if not res.get('success'):
        raise SystemExit(f"apex failed: {res.get('compileProblem') or res.get('exceptionMessage')}\n{res.get('exceptionStackTrace')}")
    # read the job id only from USER_DEBUG lines (the echoed source line also contains 'JOBID=')
    job = [l.split('JOBID=')[1].strip() for l in res['logs'].splitlines() if 'USER_DEBUG' in l and 'JOBID=' in l][0]
    log(f'DISPATCH template={tpl} record={rec} type={dtype} job={job}')
    print('job', job)
    rows = []
    for _ in range(60):
        time.sleep(5)
        rows = query("SELECT Name, x360dc__Status__c, x360dc__Document_Version_Id__c, x360dc__Fail_Reason__c "
                     f"FROM x360dc__X360_Document_Manager__c WHERE x360dc__Batch_Job_Id__c LIKE '{job[:15]}%' "
                     "ORDER BY CreatedDate DESC LIMIT 1")
        if not rows:
            continue
        m = rows[0]
        if m.get('x360dc__Document_Version_Id__c'):
            download_cv(m['x360dc__Document_Version_Id__c'], out)
            print(f"{m['Name']} {m['x360dc__Status__c']} -> {out}")
            return m
        if m['x360dc__Status__c'] in ('Failed', 'Error'):
            print(f"{m['Name']} FAILED: {m.get('x360dc__Fail_Reason__c')}")
            return m
    print('timeout; last state', rows, '- check: py idocs.py errors')


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    a = sys.argv[1:] or ['help']
    cmd = a[0]
    if cmd == 'check':
        check()
    elif cmd == 'templates':
        templates()
    elif cmd == 'errors':
        errors(a[1] if len(a) > 1 else 5)
    elif cmd == 'runs':
        runs(a[1] if len(a) > 1 else 10)
    elif cmd == 'download':
        print('ok' if download_cv(a[1], a[2]) else 'download failed')
    elif cmd == 'create-template':
        print(create_template(a[1], a[2], a[3], a[4], a[5] if len(a) > 5 else None))
    elif cmd == 'upload':
        print(*upload(a[1], a[2], a[3]))
    elif cmd == 'publish':
        publish(a[1], a[2], a[3] if len(a) > 3 else None)
    elif cmd == 'dispatch':
        dispatch(*a[1:8])
    else:
        print(__doc__)
