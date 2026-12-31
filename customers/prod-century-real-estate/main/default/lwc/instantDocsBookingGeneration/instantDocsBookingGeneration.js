import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getBookingContext from '@salesforce/apex/InstantDocsBookingGenerationController.getBookingContext';
// Shared with the bulk component: the same Apex methods do the annexure lookup, generation and progress.
import getAnnexureFile from '@salesforce/apex/InstantDocsBulkGenerationController.getAnnexureFile';
import generateDocuments from '@salesforce/apex/InstantDocsBulkGenerationController.generateDocuments';
import getProgress from '@salesforce/apex/InstantDocsBulkGenerationController.getProgress';

const POLL_INTERVAL_MS = 3000;
const MAX_POLLS = 100; // stop watching after 5 minutes
const NO_DOCUMENT_TYPE = 'Other'; // group for records whose Document Type is blank

export default class InstantDocsBookingGeneration extends LightningElement {
    @api recordId; // the booking shown on the record page
    @api flexipageRegionWidth; // SMALL when the component sits in a narrow column

    documentType;
    documentTemplateId; // the 360 InstantDocs Document Template record chosen in Template Name
    chosenFormat = ''; // picked in Output Format when the template allows any format; starts on --None--
    // The Tower's annexure file for the chosen template, as { Id, Title }.
    // undefined while it is looked up or not needed, null when the Tower has none.
    annexureFile;

    isRunning = false;
    jobId; // the InstantDocs batch job of the current run
    statusText;
    downloadUrl;
    pollTimer;
    pollCount = 0;

    // { booking, templates }: the booking with its Unit, Tower and Project, and the Tower's templates.
    @wire(getBookingContext, { bookingId: '$recordId' })
    context;

    // ---------- booking, tower and project ----------

    get tower() {
        return this.context.data?.booking.Unit__r?.Tower__r;
    }

    get towerId() {
        return this.context.data?.booking.Unit__r?.Tower__c;
    }

    get projectId() {
        return this.tower?.Project__c;
    }

    get unitProblem() {
        if (this.context.error) {
            return this.context.error.body?.message;
        }
        return this.context.data && !this.towerId
            ? "This booking has no Unit with a Tower, so its Tower and Project cannot be found. Add a Unit to the booking, then reload the page."
            : undefined;
    }

    get templateProblem() {
        return this.towerId && !this.rows.length
            ? 'No Booking document templates are set up for this Tower. Add a 360 InstantDocs Document Template record for it.'
            : undefined;
    }

    // ---------- options ----------

    get rows() {
        return this.context.data?.templates ?? [];
    }

    // Document template records of the tower grouped by Document Type.
    // The same template with and without Annexure are two choices; exact duplicates are kept once.
    get templatesByType() {
        const groups = new Map();
        this.rows.forEach((row) => {
            const type = row.Document_Type__c ?? NO_DOCUMENT_TYPE;
            if (!groups.has(type)) {
                groups.set(type, new Map());
            }
            groups.get(type).set(`${row.Template__c}-${row.Annexure__c}`, row);
        });
        return groups;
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

    // The document template record chosen in Template Name.
    get selectedRow() {
        return this.rows.find((row) => row.Id === this.documentTemplateId);
    }

    // The format fixed on the chosen InstantDocs template. Undefined when the template allows any format.
    get templateFormat() {
        const format = this.selectedRow?.Template__r.x360dc__Document_Type__c;
        return format && format.toLowerCase() !== 'any' ? format : undefined;
    }

    // Format the document is generated in: the template's own, or the user's choice when it allows any.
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

    // ---------- state shown in the template ----------

    get disabled() {
        return {
            documentType: !this.rows.length,
            template: !this.documentType,
            outputFormat: !this.selectedRow || Boolean(this.templateFormat),
            generate: this.isRunning || !this.selectedRow || !this.outputFormat
        };
    }

    get placeholder() {
        return {
            documentType: this.rows.length ? '--None--' : 'No templates for this Tower',
            template: this.documentType ? '--None--' : 'Select a Document Type first',
            outputFormat: this.selectedRow ? '--None--' : 'Select a Template first'
        };
    }

    get stepClass() {
        const css = (done) => (done ? 'step-number done' : 'step-number');
        return { one: css(this.towerId), two: css(this.selectedRow) };
    }

    // Two fields per row, or one per row when the page puts the component in a narrow column.
    get columnClass() {
        return this.flexipageRegionWidth === 'SMALL'
            ? 'slds-col slds-size_1-of-1'
            : 'slds-col slds-size_1-of-1 slds-medium-size_1-of-2';
    }

    // Step 2 puts three fields in one row: Document Type, Template Name and the narrower Output Format.
    get templateColumnClass() {
        const css = (size) =>
            this.flexipageRegionWidth === 'SMALL'
                ? 'slds-col slds-size_1-of-1'
                : `slds-col slds-size_1-of-1 slds-medium-size_${size}-of-12`;
        return { documentType: css(4), template: css(5), outputFormat: css(3) };
    }

    // ---------- handlers ----------

    handleOutputFormatChange(event) {
        this.chosenFormat = event.detail.value;
    }

    handleDocumentTypeChange(event) {
        this.documentType = event.detail.value;
        this.documentTemplateId = undefined;
    }

    // When Annexure is ticked on the chosen record, the Tower's annexure file is looked up.
    async handleTemplateChange(event) {
        const documentTemplateId = event.detail.value;
        this.documentTemplateId = documentTemplateId;
        this.annexureFile = undefined;
        if (!this.selectedRow.Annexure__c) {
            return;
        }
        try {
            const file = await getAnnexureFile({ towerId: this.towerId });
            // Ignore the answer when another template was chosen in the meantime.
            if (documentTemplateId === this.documentTemplateId) {
                this.annexureFile = file;
            }
        } catch (error) {
            this.annexureFile = null;
            this.showToast('Could not read the annexure', error.body?.message ?? error.message, 'error');
        }
    }

    async handleGenerate() {
        this.isRunning = true;
        this.downloadUrl = undefined;
        this.pollCount = 0;
        this.statusText = 'Generating the document...';
        try {
            const row = this.selectedRow;
            const result = await generateDocuments({
                templateId: row.Template__c,
                recordIds: [this.recordId],
                annexureContentDocumentId: row.Annexure__c ? this.annexureFile?.Id : undefined,
                outputFormat: this.outputFormat
            });
            this.jobId = result.jobId;
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            this.pollTimer = setInterval(() => this.checkProgress(), POLL_INTERVAL_MS);
        } catch (error) {
            this.stopPolling();
            this.showToast('The document was not generated', error.body?.message ?? error.message, 'error');
        }
    }

    async checkProgress() {
        try {
            const progress = await getProgress({ jobId: this.jobId });
            // Ignore an answer that arrives after polling has stopped.
            if (!this.pollTimer) {
                return;
            }
            this.pollCount++;
            if (progress.versionIds.length) {
                // One booking gives one file, so it is downloaded as it is, without a zip.
                this.stopPolling();
                this.downloadUrl = `/sfc/servlet.shepherd/version/download/${progress.versionIds[0]}`;
                this.statusText = 'Document generated.';
                window.location.assign(this.downloadUrl);
            } else if (progress.failed) {
                this.stopPolling();
                this.showToast(
                    'The document was not generated',
                    'InstantDocs reported a failure. The InstantDocs Manager record of this booking has the reason.',
                    'error'
                );
            } else if (this.pollCount >= MAX_POLLS) {
                this.stopPolling();
                this.showToast('Still generating', 'Check the InstantDocs Manager record of this booking.', 'warning');
            }
        } catch (error) {
            this.stopPolling();
            this.showToast('Could not read the progress', error.body?.message ?? error.message, 'error');
        }
    }

    // Ends the run. The status line stays only when there is a document to download.
    stopPolling() {
        clearInterval(this.pollTimer);
        this.pollTimer = undefined;
        this.isRunning = false;
        if (!this.downloadUrl) {
            this.statusText = undefined;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    disconnectedCallback() {
        clearInterval(this.pollTimer);
    }
}