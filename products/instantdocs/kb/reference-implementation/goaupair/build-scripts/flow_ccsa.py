r"""End-to-end CCSA button flow from the CLI, calling the same Apex the launcher page calls.
Usage: py flow_ccsa.py <HFApp Id> <out.pdf> [--keep]   (--keep leaves the part PDFs and thumbnails on the record)"""
import sys, json, time, subprocess, tempfile, os
import gapdocs
T0 = time.time()


def apex(expr):
    code = f"System.debug('OUT=' + JSON.serialize({expr}));"
    f = tempfile.NamedTemporaryFile('w', suffix='.apex', delete=False, encoding='utf-8'); f.write(code); f.close()
    r = subprocess.run([gapdocs.SF, 'apex', 'run', '-o', gapdocs.ORG, '-f', f.name, '--json'], capture_output=True, text=True, encoding='utf-8')
    os.unlink(f.name)
    res = json.loads(r.stdout)['result']
    if not res.get('success'):
        raise SystemExit(f"apex failed: {res.get('compileProblem') or res.get('exceptionMessage')}")
    line = [l for l in res['logs'].splitlines() if 'USER_DEBUG' in l and 'OUT=' in l][0]
    return json.loads(line.split('OUT=', 1)[1])


def lst(xs):
    return 'new List<String>{' + ','.join(f"'{x}'" for x in xs) + '}'


def wait(jobs):
    for _ in range(120):
        st = apex(f"GAP_InstantDocsService.status({lst(sorted({j['jobId'] for j in jobs}))}, {lst([j['key'] for j in jobs])})")
        if any(s['status'] in ('Failed', 'Error') for s in st):
            raise SystemExit(f'failed: {st}')
        if all(s.get('documentId') for s in st):
            return {s['key']: s for s in st}
        time.sleep(5)
    raise SystemExit(f'timeout: {st}')


if __name__ == '__main__':
    HF, OUT = sys.argv[1], sys.argv[2]
    KEEP = '--keep' in sys.argv
    S = 'GAP_InstantDocsService'
    versions = apex(f"{S}.prepareCcsa('{HF}')")
    print(f'{time.time()-T0:5.0f}s prepare: {len(versions)} photos')
    thumbs = {}
    for i in range(0, len(versions), 10):
        thumbs.update(apex(f"{S}.makeThumbnails('{HF}', {lst(versions[i:i + 10])})"))
    print(f'{time.time()-T0:5.0f}s thumbnails: {len(thumbs)}')
    mp = 'new Map<String,String>{' + ','.join(f"'{k}'=>'{v}'" for k, v in thumbs.items()) + '}'
    jobs = apex(f"{S}.startCcsa('{HF}', {mp})")
    print(f'{time.time()-T0:5.0f}s started:', [(j['key'], j['jobId']) for j in jobs])
    st = wait(jobs)
    doc = {k: v['documentId'] for k, v in st.items()}
    print(f'{time.time()-T0:5.0f}s parts done:', doc)
    pkg = apex(f"{S}.finishCcsa('{HF}', '{doc['ccsa']}', '{doc.get('hfp') or ''}')")
    st2 = wait([pkg])['package']
    gapdocs.download_cv(st2['versionId'], OUT)
    print(f'{time.time()-T0:5.0f}s package done -> {OUT}')
    if not KEEP:
        code = f"{S}.removeParts({lst(list(doc.values()) + list(thumbs.values()))});"
        f = tempfile.NamedTemporaryFile('w', suffix='.apex', delete=False, encoding='utf-8'); f.write(code); f.close()
        subprocess.run([gapdocs.SF, 'apex', 'run', '-o', gapdocs.ORG, '-f', f.name], capture_output=True)
        os.unlink(f.name)
        gapdocs.log(f'CLEANUP removed {len(doc) + len(thumbs)} temporary files for {HF}')
        print(f'{time.time()-T0:5.0f}s removed {len(doc)} part PDFs + {len(thumbs)} thumbnails')
