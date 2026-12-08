/**
 * Go Au Pair - 360 InstantDocs button page (runs next to the Conga buttons).
 * Opened by a detail-page button: /lightning/cmp/c__gapIdocsLauncher?c__recordId=<Id>&c__doc=CCSA
 * CCSA: pre-check -> photo previews (10 per call) -> CCSA + Host Family Profile parts -> cover sheet package
 *       -> temporary files removed. The result is one PDF on the HF App, like Conga's.
 */
import { LightningElement, wire } from 'lwc';
import { CurrentPageReference, NavigationMixin } from 'lightning/navigation';
import prepareCcsa from '@salesforce/apex/GAP_InstantDocsService.prepareCcsa';
import startThumbnails from '@salesforce/apex/GAP_InstantDocsService.startThumbnails';
import thumbnailStatus from '@salesforce/apex/GAP_InstantDocsService.thumbnailStatus';
import startCcsa from '@salesforce/apex/GAP_InstantDocsService.startCcsa';
import finishCcsa from '@salesforce/apex/GAP_InstantDocsService.finishCcsa';
import status from '@salesforce/apex/GAP_InstantDocsService.status';
import removeParts from '@salesforce/apex/GAP_InstantDocsService.removeParts';
import startDoc from '@salesforce/apex/GAP_InstantDocsService.startDoc';

/** One-step documents: c__doc value -> page title (same documents as the Conga links/buttons). */
const SINGLE = {
    TRANSITION: '360 Transition Cover Sheet (InstantDocs)',
    SUPPORT: '360 Support Letter (InstantDocs)',
    WS_LABELS: '360 Labels (InstantDocs)',
    WS_NAMETAGS: '360 Name Tags (InstantDocs)',
    WS_LETTERS: '360 Support Letters (InstantDocs)'
};
const POLL_MS = 4000;
const MAX_POLLS = 120; // 8 minutes

export default class GapIdocsLauncher extends NavigationMixin(LightningElement) {
    recordId;
    doc;
    steps = [];
    error;
    resultDocumentId;
    running = false;
    started = false;

    @wire(CurrentPageReference)
    setPage(ref) {
        if (!ref || this.started) {
            return;
        }
        this.recordId = ref.state.c__recordId;
        this.doc = (ref.state.c__doc || '').toUpperCase();
        this.started = true;
        this.run();
    }

    get title() {
        return this.doc === 'CCSA' ? '360 CCSA - Child Care Services Agreement (InstantDocs)' : SINGLE[this.doc] || '360 InstantDocs';
    }

    get backLabel() {
        return this.doc === 'CCSA' ? 'Back to HF App' : 'Back to record';
    }

    get done() {
        return !!this.resultDocumentId;
    }

    step(text) {
        this.steps = [...this.steps.map((s) => ({ ...s, current: false })), { key: this.steps.length, text, current: true }];
    }

    update(text) {
        const s = [...this.steps];
        s[s.length - 1] = { ...s[s.length - 1], text };
        this.steps = s;
    }

    async run() {
        this.running = true;
        try {
            if (this.doc === 'CCSA') {
                await this.runCcsa();
            } else if (SINGLE[this.doc]) {
                await this.runSingle();
            } else {
                throw new Error('Unknown document: ' + this.doc);
            }
        } catch (e) {
            this.error = (e && e.body && e.body.message) || (e && e.message) || String(e);
            // a failed run must not leave its photo previews / part PDFs on the record
            if (this.tempIds.length) {
                try {
                    await removeParts({ documentIds: this.tempIds });
                } catch (ignore) {
                    // nothing more to do; the error above is what the user needs
                }
            }
        } finally {
            this.running = false;
        }
    }

    /** Temporary files of the current run (photo previews, part PDFs). */
    tempIds = [];

    async runSingle() {
        this.step('Generating the document…');
        const jobs = await startDoc({ recordId: this.recordId, doc: this.doc });
        const res = await this.waitFor(jobs);
        this.resultDocumentId = res.doc.documentId;
        this.step('Done. The PDF is saved under Files on this record.');
    }

    async runCcsa() {
        this.step('Checking the HF App…');
        const versions = await prepareCcsa({ hfappId: this.recordId });

        let thumbs = {};
        if (versions.length) {
            // previews are made by a background job (a Lightning page session cannot read them)
            this.step(`Preparing photos 0 of ${versions.length}…`);
            const runKey = await startThumbnails({ hfappId: this.recordId, versionIds: versions });
            for (let i = 0; i < MAX_POLLS; i++) {
                // eslint-disable-next-line no-await-in-loop, @lwc/lwc/no-async-operation
                await new Promise((r) => setTimeout(r, POLL_MS));
                // eslint-disable-next-line no-await-in-loop
                const st = await thumbnailStatus({ hfappId: this.recordId, runKey, total: versions.length });
                thumbs = st.thumbByVersion || {};
                this.update(`Preparing photos ${Object.keys(thumbs).length} of ${versions.length}…`);
                if (st.done) {
                    break;
                }
            }
            const ok = Object.keys(thumbs).length;
            this.update(ok === versions.length
                ? `Photos ready: ${ok} of ${versions.length}.`
                : `Photos ready: ${ok} of ${versions.length} (${versions.length - ok} could not be read and are left out).`);
        }
        const temp = Object.values(thumbs);
        this.tempIds = [...temp];

        this.step('Generating the CCSA and the Host Family Profile…');
        const jobs = await startCcsa({ hfappId: this.recordId, thumbByVersion: thumbs });
        const parts = await this.waitFor(jobs);
        this.tempIds = [...temp, parts.ccsa.documentId, ...(parts.hfp ? [parts.hfp.documentId] : [])];

        this.step('Adding the cover sheet and joining the documents…');
        const pkg = await finishCcsa({
            hfappId: this.recordId,
            ccsaDocumentId: parts.ccsa.documentId,
            hfpDocumentId: parts.hfp ? parts.hfp.documentId : null
        });
        const fin = await this.waitFor([pkg]);
        this.resultDocumentId = fin.package.documentId;

        this.step('Tidying up temporary files…');
        try {
            await removeParts({ documentIds: this.tempIds });
            this.tempIds = [];
        } catch (e) {
            // the document is ready; leftover temporary files do not block the user
        }
        this.step('Done. The PDF is saved under Files on this HF App.');
    }

    async waitFor(jobs) {
        const jobIds = [...new Set(jobs.map((j) => j.jobId))];
        const keys = jobs.map((j) => j.key);
        for (let i = 0; i < MAX_POLLS; i++) {
            // eslint-disable-next-line no-await-in-loop, @lwc/lwc/no-async-operation
            await new Promise((r) => setTimeout(r, POLL_MS));
            // eslint-disable-next-line no-await-in-loop
            const st = await status({ jobIds, expectedKeys: keys });
            const failed = st.find((s) => s.status === 'Failed' || s.status === 'Error');
            if (failed) {
                throw new Error('Generation failed (' + failed.key + '): ' + (failed.failReason || 'no reason given'));
            }
            if (st.every((s) => s.documentId)) {
                return Object.fromEntries(st.map((s) => [s.key, s]));
            }
        }
        throw new Error('Generation is taking longer than expected. Check Files on the HF App in a few minutes.');
    }

    openFile() {
        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: { pageName: 'filePreview' },
            state: { selectedRecordId: this.resultDocumentId }
        });
    }

    back() {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: this.recordId, actionName: 'view' }
        });
    }
}