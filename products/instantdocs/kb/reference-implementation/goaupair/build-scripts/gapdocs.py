r"""Helpers for building 360 InstantDocs (x360dc) templates in the Go Au Pair QA sandbox via the sf CLI.
All writes are logged to build/log/actions.log.  Org alias: GoAuPairQA.

  py gapdocs.py create-template <Name> <SObject> <PDF|DOCX> <DocumentName> [query.soql]   -> prints template Id
  py gapdocs.py upload <file> <Title> <FirstPublishLocationId>                             -> prints ContentVersion + ContentDocument Id
  py gapdocs.py publish <templateId> <file.docx> [query.soql]                              -> new active version (verified)
  py gapdocs.py dispatch <templateId> <recordId> <SObject> <PDF|DOCX> <objectFields.json|-> <wrapper.json|-> <outfile>
"""
import sys, os, json, base64, subprocess, tempfile, time, datetime

ORG = 'GoAuPairQA'
SF = os.path.join(os.environ['APPDATA'], 'npm', 'sf.cmd')
API = '/services/data/v62.0'
HERE = os.path.dirname(os.path.abspath(__file__))
LOG = os.path.join(HERE, 'log')
os.makedirs(LOG, exist_ok=True)


def log(msg):
    with open(os.path.join(LOG, 'actions.log'), 'a', encoding='utf-8') as f:
        f.write(f'{datetime.datetime.now(datetime.timezone.utc):%Y-%m-%dT%H:%M:%SZ} {msg}\n')


def sf(*args, body=None, raw=False):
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


def query(soql):
    r = sf('data', 'query', '-q', soql, '--json')
    if r.get('status') != 0:
        raise SystemExit(f'query failed: {r.get("message")}')
    return r['result']['records']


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


def download_cv(cv, out):
    r = sf('api', 'request', 'rest', f'{API}/sobjects/ContentVersion/{cv}/VersionData', '--stream-to-file', out, raw=True)
    return os.path.exists(out) and os.path.getsize(out) > 200


def publish(tpl, docx, qfile=None):
    before = query(f"SELECT Name, x360dc__Active_Version_Id__c, x360dc__Object_Query__c FROM x360dc__Template__c WHERE Id='{tpl}'")[0]
    json.dump(before, open(os.path.join(LOG, f'backup_{tpl}_{int(time.time())}.json'), 'w', encoding='utf-8'))
    cv, _ = upload(docx, 'UploadedFromWord', tpl, 'WordDoc.docx')
    # REST PATCH via `sf api request rest` silently changes nothing on this object; `sf data update record` works.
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
    assert chk['x360dc__Active_Version_Id__c'] == cv and chk['x360dc__IsActive__c'], chk
    v = os.path.join(LOG, f'verify_{cv}.docx')
    download_cv(cv, v)
    same = open(v, 'rb').read() == open(docx, 'rb').read()
    os.unlink(v)
    assert same, 'uploaded bytes differ'
    log(f'PUBLISH {tpl} ({before["Name"]}) active {before["x360dc__Active_Version_Id__c"]} -> {cv} file={os.path.basename(docx)} query={"yes" if qfile else "no"}')
    print(f'published {os.path.basename(docx)} -> {tpl} as {cv} (verified)')
    return cv


def apex_str(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'") + "'"


def dispatch(tpl, rec, sobj, dtype, ofile, wfile, out):
    of = open(ofile, encoding='utf-8').read() if ofile != '-' else None
    wf = open(wfile, encoding='utf-8').read() if wfile != '-' else None
    apex = ['Map<String,Object> fm = new Map<String,Object>{',
            f"  'x360dc__Template__c' => {apex_str(tpl)}, 'x360dc__Parent_Record_Id__c' => {apex_str(rec)},",
            f"  'x360dc__Parent_Object_Name__c' => {apex_str(sobj)}, 'x360dc__Created_From__c' => {apex_str(os.environ.get('CREATED_FROM', 'Detail Page Button'))},",
            f"  'x360dc__Status__c' => 'Draft', 'x360dc__Document_Type__c' => {apex_str(dtype)} }};"]
    if of:
        apex.append(f"fm.put('listOfObjectFields', {apex_str(json.dumps(json.loads(of)))});")
    if wf:
        apex.append(f"fm.put('listOfWrapper', {'JSON.deserializeUntyped(' + apex_str(json.dumps(json.loads(wf))) + ')' if os.environ.get('WR_OBJ') else apex_str(json.dumps(json.loads(wf)))});")
    apex.append("String jobId = x360dc.DocumentGeneration.dispatch(new List<Map<String,Object>>{ fm });")
    apex.append("System.debug('JOBID=' + jobId);")
    f = tempfile.NamedTemporaryFile('w', suffix='.apex', delete=False, encoding='utf-8')
    f.write('\n'.join(apex))
    f.close()
    r = subprocess.run([SF, 'apex', 'run', '-o', ORG, '-f', f.name, '--json'], capture_output=True, text=True, encoding='utf-8')
    os.unlink(f.name)
    res = json.loads(r.stdout)['result']
    if not res.get('success'):
        raise SystemExit(f"apex failed: {res.get('compileProblem') or res.get('exceptionMessage')}\n{res.get('exceptionStackTrace')}")
    job = [l.split('JOBID=')[1].strip() for l in res['logs'].splitlines() if 'USER_DEBUG' in l and 'JOBID=' in l][0]
    log(f'DISPATCH template={tpl} record={rec} type={dtype} job={job}')
    print('job', job)
    for _ in range(60):
        time.sleep(5)
        rows = query("SELECT Name, x360dc__Status__c, x360dc__Document_Version_Id__c, x360dc__Fail_Reason__c "
                     f"FROM x360dc__X360_Document_Manager__c WHERE x360dc__Batch_Job_Id__c LIKE '{job[:15]}%' ORDER BY CreatedDate DESC LIMIT 1")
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
    print('timeout; last state', rows)


if __name__ == '__main__':
    a = sys.argv[1:]
    if a[0] == 'create-template':
        print(create_template(a[1], a[2], a[3], a[4], a[5] if len(a) > 5 else None))
    elif a[0] == 'upload':
        print(*upload(a[1], a[2], a[3]))
    elif a[0] == 'publish':
        publish(a[1], a[2], a[3] if len(a) > 3 else None)
    elif a[0] == 'dispatch':
        dispatch(*a[1:8])
