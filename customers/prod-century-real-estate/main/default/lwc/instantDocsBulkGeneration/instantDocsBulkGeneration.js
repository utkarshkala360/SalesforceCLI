import { LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { loadScript } from 'lightning/platformResourceLoader';
import JSZIP from '@salesforce/resourceUrl/jszip';
import getFileContents from '@salesforce/apex/InstantDocsBulkGenerationController.getFileContents';
import getDocumentTemplates from '@salesforce/apex/InstantDocsBulkGenerationController.getDocumentTemplates';
import getReports from '@salesforce/apex/InstantDocsBulkGenerationController.getReports';
import getReportRecordIds from '@salesforce/apex/InstantDocsBulkGenerationController.getReportRecordIds';
import getAnnexureFile from '@salesforce/apex/InstantDocsBulkGenerationController.getAnnexureFile';
import generateDocuments from '@salesforce/apex/InstantDocsBulkGenerationController.generateDocuments';
import getProgress from '@salesforce/apex/InstantDocsBulkGenerationController.getProgress';

const REPORT_ID_PATTERN = /\/Report\/(00O\w{12,15})/;
const POLL_INTERVAL_MS = 5000;
const MAX_POLLS = 360; // stop watching after 30 minutes
const IDS_PER_CALL = 200; // file Ids offered to Apex at a time; it returns as many files as fit in one response
const FILES_PER_ZIP = 400; // fallback links only: Salesforce rejects a download URL that lists many more Ids
const NO_DOCUMENT_TYPE = 'Other'; // group for records whose Document Type is blank

export default class InstantDocsBulkGeneration extends LightningElement {
    projectId;
    towerId;
    documentType;
    documentTemplateId; // the 360 InstantDocs Document Template record chosen in Template Name
    templateId; // the InstantDocs template that record points to
    chosenFormat = ''; // picked in Output Format when the template allows any format; starts on --None--
    reportMode = 'pick';
    objectName;
    pickedReportId;
    reportUrl = '';
    reportUrlPattern = '.*/Report/00O\\w{12,15}.*';

    recordIds = new Set(); // record Ids found in the chosen report
    loadedKey; // report and template the Ids were read for
    isReadingReport = false;

    // The Tower's annexure file for the chosen template, as { Id, Title }.
    // undefined while it is looked up or not needed, null when the Tower has none.
    annexureFile;
    // ContentDocument Id of that file. Set only when the chosen record has Annexure ticked and a file was found.
    annexureContentDocumentId;

    isRunning = false;
    job; // { jobId, total, zipName } of the current run; jobId is the InstantDocs batch job
    progress = { failed: 0, versionIds: [] };
    pollTimer;
    pollCount = 0;

    zipStatus; // text under the progress bar while the zip is built
    zipUrl; // the finished zip, kept in the browser for "Download zip again"
    zipFailed = false; // shows the Salesforce download links when the zip could not be built

    @wire(getDocumentTemplates, { towerId: '$towerId' })
    documentTemplates;

    @wire(getReports, { objectName: '$objectName' })
    reports;

    // ---------- options ----------

    get documentTemplateRows() {
        return this.towerId ? (this.documentTemplates.data ?? []) : [];
    }

    // Document template records of the tower grouped by Document Type.
    // The same template with and without Annexure are two choices; exact duplicates are kept once.
    get templatesByType() {
        const groups = new Map();
        this.documentTemplateRows.forEach((row) => {
            const type = row.Document_Type__c ?? NO_DOCUMENT_TYPE;
            if (!groups.has(type)) {
                groups.set(type, new Map());
            }
            groups.get(type).set(`${row.Template__c}-${row.Annexure__c}`, row);
        });
        return groups;
    }

    // The document template record chosen in Template Name.
    get selectedRow() {
        return this.documentTemplateRows.find((row) => row.Id === this.documentTemplateId);
    }

    // The format fixed on the chosen InstantDocs template. Undefined when the template allows any format.
    get templateFormat() {
        const format = this.selectedRow?.Template__r.x360dc__Document_Type__c;
        return format && format.toLowerCase() !== 'any' ? format : undefined;
    }

    // Format the documents are generated in: the template's own, or the user's choice when it allows any.
    // Empty until a template is chosen, and when --None-- is picked. Generate stays disabled then: InstantDocs needs a format.
    get outputFormat() {
        return this.selectedRow ? (this.templateFormat ?? this.chosenFormat) : undefined;
    }

    get outputFormatOptions() {
        if (this.templateFormat) {
            return [{ label: this.templateFormat, value: this.templateFormat }];
        }
        return ['', 'PDF', 'DOCX', 'DOC'].map((format) => ({ label: format || '--None--', value: format }));
    }

    // One option per Document Type, with the number of templates in it.
    get documentTypeOptions() {
        return [...this.templatesByType].map(([type, templates]) => ({
            label: type,
            value: type,
            description: templates.size === 1 ? '1 template' : `${templates.size} templates`
        }));
    }

    // The InstantDocs templates of the selected Document Type, shown by their template name.
    get templateOptions() {
        const templates = this.templatesByType.get(this.documentType) ?? new Map();
        return [...templates.values()].map((row) => ({
            label: row.Annexure__c ? `${row.Template__r.Name} (with Annexure)` : row.Template__r.Name,
            value: row.Id
        }));
    }

    // Red warning in step 2: InstantDocs leaves the annexure out of a document that is not a PDF.
    get annexureWarning() {
        const row = this.selectedRow;
        return row?.Annexure__c && this.annexureFile && this.outputFormat && this.outputFormat !== 'PDF'
            ? `"${row.Template__r.Name}" will be generated without the Annexure (${this.annexureFile.Title}). To include the annexure, select PDF.`
            : undefined;
    }

    // Step 2 note: the InstantDocs document name, and whether the Tower's annexure file comes with it.
    get annexureMessage() {
        const row = this.selectedRow;
        if (!row || this.annexureWarning) {
            return undefined;
        }
        const name = row.Template__r.x360dc__Document_Name__c ?? row.Template__r.Name;
        const format = this.outputFormat ? `as ${this.outputFormat}, ` : '';
        if (!row.Annexure__c) {
            return `"${name}" will be generated ${format}without Annexure.`;
        }
        if (this.annexureFile === null) {
            return `"${name}" will be generated ${format}without Annexure: the Tower has no file with "annexure" in its title.`;
        }
        return this.annexureFile
            ? `"${name}" will be generated ${format}with Annexure (${this.annexureFile.Title}).`
            : `"${name}" will be generated ${format}with Annexure.`;
    }

    get objectOptions() {
        const names = new Set(this.documentTemplateRows.map((row) => row.Template__r.x360dc__SObject_Name__c));
        return [...names].map((name) => ({ label: name, value: name }));
    }

    get reportOptions() {
        return (this.reports.data ?? []).map((report) => ({
            label: `${report.Name} (${report.FolderName})`,
            value: report.Id
        }));
    }

    // No filter until a Project is chosen: a filter with an empty value makes the record picker show an error.
    get towerFilter() {
        return this.projectId
            ? { criteria: [{ fieldPath: 'Project__c', operator: 'eq', value: this.projectId }] }
            : undefined;
    }

    // ---------- state shown in the template ----------

    get reportId() {
        return this.isPickMode ? this.pickedReportId : this.reportUrl.match(REPORT_ID_PATTERN)?.[1];
    }

    get isPickMode() {
        return this.reportMode === 'pick';
    }

    get modeVariant() {
        return { pick: this.isPickMode ? 'brand' : 'neutral', url: this.isPickMode ? 'neutral' : 'brand' };
    }

    get disabled() {
        return {
            tower: !this.projectId,
            documentType: !this.towerId,
            template: !this.documentType,
            outputFormat: !this.selectedRow || Boolean(this.templateFormat),
            report: !this.objectName,
            generate: this.isRunning || !(this.towerId && this.templateId && this.outputFormat && this.recordIds.size)
        };
    }

    get placeholder() {
        return {
            tower: this.projectId ? 'Search Towers...' : 'Select a Project first',
            documentType: this.towerId ? '--None--' : 'Select a Tower first',
            template: this.documentType ? '--None--' : 'Select a Document Type first',
            outputFormat: this.selectedRow ? '--None--' : 'Select a Template first',
            report: this.objectName ? '--None--' : 'Select an Object first'
        };
    }

    get stepClass() {
        const css = (done) => (done ? 'step-number done' : 'step-number');
        return { one: css(this.towerId), two: css(this.templateId), three: css(this.recordIds.size) };
    }

    get loadError() {
        return (this.documentTemplates.error ?? this.reports.error)?.body?.message;
    }

    get percent() {
        return Math.round(((this.progress.versionIds.length + this.progress.failed) / this.job.total) * 100);
    }

    get progressText() {
        const text = `${this.progress.versionIds.length} of ${this.job.total} documents generated`;
        return this.progress.failed ? `${text}, ${this.progress.failed} failed` : text;
    }

    // Fallback, shown only when the zip could not be built in the browser: Salesforce's own
    // multi-file download, which zips up to 400 files per link.
    get downloads() {
        const ids = this.zipFailed ? this.progress.versionIds : [];
        const links = [];
        for (let start = 0; start < ids.length; start += FILES_PER_ZIP) {
            const chunk = ids.slice(start, start + FILES_PER_ZIP);
            links.push({
                label: `Download files ${start + 1}-${start + chunk.length}`,
                url: `/sfc/servlet.shepherd/version/download/${chunk.join('/')}`
            });
        }
        return links;
    }

    // ---------- handlers ----------

    handleProjectChange(event) {
        this.projectId = event.detail.recordId;
        this.refs.towerPicker.clearSelection();
        this.towerId = undefined;
        this.documentType = undefined;
        this.documentTemplateId = undefined;
        this.templateId = undefined;
        this.loadRecordIds();
    }

    handleTowerChange(event) {
        this.towerId = event.detail.recordId ?? undefined;
        this.documentType = undefined;
        this.documentTemplateId = undefined;
        this.templateId = undefined;
        this.loadRecordIds();
    }

    handleDocumentTypeChange(event) {
        this.documentType = event.detail.value;
        this.documentTemplateId = undefined;
        this.templateId = undefined;
        this.loadRecordIds();
    }

    // Keeps the chosen InstantDocs template and preselects the object it is built on.
    // When Annexure is ticked on the record, the Tower's annexure file is looked up as well.
    async handleTemplateChange(event) {
        const documentTemplateId = event.detail.value;
        this.documentTemplateId = documentTemplateId;
        const row = this.selectedRow;
        this.templateId = row.Template__c;
        this.objectName = row.Template__r.x360dc__SObject_Name__c;
        this.pickedReportId = undefined;
        this.annexureFile = undefined;
        this.annexureContentDocumentId = undefined;
        this.loadRecordIds();
        if (!row.Annexure__c) {
            return;
        }
        try {
            const file = await getAnnexureFile({ towerId: this.towerId });
            // Ignore the answer when another template was chosen in the meantime.
            if (documentTemplateId === this.documentTemplateId) {
                this.annexureFile = file;
                this.annexureContentDocumentId = file?.Id;
                // eslint-disable-next-line no-console
                console.log('Annexure ContentDocument Id:', this.annexureContentDocumentId);
            }
        } catch (error) {
            this.annexureFile = null;
            this.showToast('Could not read the annexure', error.body?.message ?? error.message, 'error');
        }
    }

    handleObjectChange(event) {
        this.objectName = event.detail.value;
        this.pickedReportId = undefined;
        this.loadRecordIds();
    }

    handleModeChange(event) {
        this.reportMode = event.target.value;
        this.loadRecordIds();
    }

    // Used by the inputs whose name matches the property they set.
    handleChange(event) {
        this[event.target.name] = event.detail.value;
        this.loadRecordIds();
    }

    // Runs the chosen report once per report and template, and stores the record Ids it lists in a Set.
    async loadRecordIds() {
        const reportId = this.reportId;
        const templateId = this.templateId;
        const key = `${reportId}-${templateId}`;
        if (key === this.loadedKey) {
            return;
        }
        this.loadedKey = key;
        this.recordIds = new Set();
        this.isReadingReport = Boolean(reportId && templateId);
        if (!this.isReadingReport) {
            return;
        }
        try {
            const ids = await getReportRecordIds({ reportId, templateId });
            // Ignore the answer when the selection changed while the report was running.
            if (key === this.loadedKey) {
                this.recordIds = new Set(ids);
            }
        } catch (error) {
            if (key === this.loadedKey) {
                this.showToast('Could not read the report', error.body?.message ?? error.message, 'error');
            }
        } finally {
            if (key === this.loadedKey) {
                this.isReadingReport = false;
            }
        }
    }

    async handleGenerate() {
        this.isRunning = true;
        this.progress = { failed: 0, versionIds: [] };
        this.pollCount = 0;
        this.releaseZip();
        try {
            // The zip name is fixed at the start, so changing the selection during the run does not affect it.
            const zipName = `${this.selectedRow.Template__r.Name.replace(/[\\/:*?"<>|]/g, '-')}.zip`;
            const result = await generateDocuments({
                templateId: this.templateId,
                recordIds: [...this.recordIds],
                annexureContentDocumentId: this.annexureContentDocumentId,
                outputFormat: this.outputFormat
            });
            this.job = { ...result, zipName };
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            this.pollTimer = setInterval(() => this.checkProgress(), POLL_INTERVAL_MS);
        } catch (error) {
            this.isRunning = false;
            this.showToast('Documents were not generated', error.body?.message ?? error.message, 'error');
        }
    }

    async checkProgress() {
        try {
            const progress = await getProgress({ jobId: this.job.jobId });
            // Ignore an answer that arrives after polling has stopped.
            if (!this.pollTimer) {
                return;
            }
            this.progress = progress;
            const isFinished = progress.versionIds.length + progress.failed >= this.job.total;
            this.pollCount++;
            if (isFinished) {
                clearInterval(this.pollTimer);
                this.pollTimer = undefined;
                this.showToast('Documents generated', this.progressText, progress.failed ? 'warning' : 'success');
                // Generate stays disabled until the zip is built and saved.
                await this.downloadZip();
                this.isRunning = false;
            } else if (this.pollCount >= MAX_POLLS) {
                this.stopPolling();
                this.showToast('Still generating', 'Check the InstantDocs Manager records for the rest.', 'warning');
            }
        } catch (error) {
            this.stopPolling();
            this.showToast('Could not read the progress', error.body?.message ?? error.message, 'error');
        }
    }

    // Builds one zip of the generated documents in the browser and saves it.
    // Apex hands over the file contents a few at a time, so no single call exceeds its memory limit.
    async downloadZip() {
        const versionIds = this.progress.versionIds;
        if (!versionIds.length) {
            return;
        }
        try {
            await loadScript(this, JSZIP);
            const zip = new window.JSZip();
            const nameCounts = new Map();
            let pending = versionIds;
            while (pending.length) {
                this.zipStatus = `Preparing zip: ${versionIds.length - pending.length} of ${versionIds.length} files`;
                // eslint-disable-next-line no-await-in-loop
                const files = await getFileContents({ versionIds: pending.slice(0, IDS_PER_CALL) });
                if (!files.length) {
                    throw new Error('Some generated files could not be read.');
                }
                files.forEach((file) => {
                    // Documents of one template often share a title, so a repeated name gets a number.
                    const count = (nameCounts.get(file.name) ?? 0) + 1;
                    nameCounts.set(file.name, count);
                    const dot = file.name.includes('.') ? file.name.lastIndexOf('.') : file.name.length;
                    const name =
                        count === 1 ? file.name : `${file.name.slice(0, dot)} (${count})${file.name.slice(dot)}`;
                    zip.file(name, file.data, { base64: true });
                });
                // Ids are compared on their first 15 characters, which are the same in both Id formats.
                const done = new Set(files.map((file) => file.id.slice(0, 15)));
                pending = pending.filter((id) => !done.has(id.slice(0, 15)));
            }

            this.zipStatus = 'Saving zip...';
            const blob = await zip.generateAsync({ type: 'blob' });
            this.zipUrl = URL.createObjectURL(blob);
            const link = document.createElement('a');
            link.href = this.zipUrl;
            link.download = this.job.zipName;
            link.click();
            this.zipStatus = `${versionIds.length} files saved as ${this.job.zipName}.`;
        } catch (error) {
            this.zipFailed = true;
            this.zipStatus = undefined;
            this.showToast(
                'Could not build the zip',
                `${error.body?.message ?? error.message} Use the download links under the progress bar.`,
                'warning'
            );
        }
    }

    // Frees the previous run's zip from browser memory.
    releaseZip() {
        if (this.zipUrl) {
            URL.revokeObjectURL(this.zipUrl);
        }
        this.zipUrl = undefined;
        this.zipStatus = undefined;
        this.zipFailed = false;
    }

    stopPolling() {
        clearInterval(this.pollTimer);
        this.pollTimer = undefined;
        this.isRunning = false;
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    disconnectedCallback() {
        clearInterval(this.pollTimer);
        this.releaseZip();
    }
}