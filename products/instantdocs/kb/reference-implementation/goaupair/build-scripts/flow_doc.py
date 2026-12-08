r"""Generate one single-step document through GAP_InstantDocsService.startDoc (what the button page calls).
Usage: py flow_doc.py <recordId> <DOC> <out.pdf>      DOC = TRANSITION | SUPPORT | WS_LABELS | WS_NAMETAGS | WS_LETTERS"""
import sys, time
import gapdocs
from flow_ccsa import apex, lst   # noqa: E402  (flow_ccsa runs nothing on import when used as a module)

REC, DOC, OUT = sys.argv[1:4]
t0 = time.time()
jobs = apex(f"GAP_InstantDocsService.startDoc('{REC}', '{DOC}')")
for _ in range(90):
    time.sleep(4)
    st = apex(f"GAP_InstantDocsService.status({lst([jobs[0]['jobId']])}, {lst(['doc'])})")[0]
    if st['status'] in ('Failed', 'Error'):
        raise SystemExit(f"{DOC} FAILED: {st.get('failReason')}")
    if st.get('versionId'):
        gapdocs.download_cv(st['versionId'], OUT)
        print(f'{DOC}: {time.time() - t0:.0f}s -> {OUT}')
        break
else:
    print(DOC, 'timeout', st)
