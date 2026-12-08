import { LightningElement, wire } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getDocumentTemplates from "@salesforce/apex/InstantDocsBulkGenerationController.getDocumentTemplates";
import getReports from "@salesforce/apex/InstantDocsBulkGenerationController.getReports";
import getReportRecordIds from "@salesforce/apex/InstantDocsBulkGenerationController.getReportRecordIds";
import getAnnexureFile from "@salesforce/apex/InstantDocsBulkGenerationController.getAnnexureFile";
import generateDocuments from "@salesforce/apex/InstantDocsBulkGenerationController.generateDocuments";
import getProgress from "@salesforce/apex/InstantDocsBulkGenerationController.getProgress";

const REPORT_ID_PATTERN = /\/Report\/(00O\w{12,15})/;
const POLL_INTERVAL_MS = 5000;
const MAX_POLLS = 360; // stop watching after 30 minutes
const FILES_PER_ZIP = 400; // Salesforce rejects a download URL that lists many more file Ids than this
const NO_DOCUMENT_TYPE = "Other"; // group for records whose Document Type is blank

export default class InstantDocsBulkGeneration extends LightningElement {
  projectId;
  towerId;
  documentType;
  documentTemplateId; // the 360 InstantDocs Document Template record chosen in Template Name
  templateId; // the InstantDocs template that record points to
  reportMode = "pick";
  objectName;
  pickedReportId;
  reportUrl = "";
  reportUrlPattern = ".*/Report/00O\\w{12,15}.*";

  recordIds = new Set(); // record Ids found in the chosen report
  loadedKey; // report and template the Ids were read for
  isReadingReport = false;

  // The Tower's annexure file for the chosen template: undefined while it is looked up or not needed,
  // null when the Tower has none.
  annexureFile;

  isRunning = false;
  job; // { jobId, total, annexureVersionId } of the current run; jobId is the InstantDocs batch job
  progress = { failed: 0, versionIds: [] };
  pollTimer;
  pollCount = 0;

  @wire(getDocumentTemplates, { towerId: "$towerId" })
  documentTemplates;

  @wire(getReports, { objectName: "$objectName" })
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
    return this.documentTemplateRows.find(
      (row) => row.Id === this.documentTemplateId
    );
  }

  // One option per Document Type, with the number of templates in it.
  get documentTypeOptions() {
    return [...this.templatesByType].map(([type, templates]) => ({
      label: type,
      value: type,
      description:
        templates.size === 1 ? "1 template" : `${templates.size} templates`
    }));
  }

  // The InstantDocs templates of the selected Document Type, shown by their template name.
  get templateOptions() {
    const templates = this.templatesByType.get(this.documentType) ?? new Map();
    return [...templates.values()].map((row) => ({
      label: row.Annexure__c
        ? `${row.Template__r.Name} (with Annexure)`
        : row.Template__r.Name,
      value: row.Id
    }));
  }

  // Step 2 note: the InstantDocs document name, and whether the Tower's annexure file comes with it.
  get annexureMessage() {
    const row = this.selectedRow;
    if (!row) {
      return undefined;
    }
    const name =
      row.Template__r.x360dc__Document_Name__c ?? row.Template__r.Name;
    if (!row.Annexure__c) {
      return `"${name}" will be generated without Annexure.`;
    }
    if (this.annexureFile === null) {
      return `"${name}" will be generated without Annexure: the Tower has no file with "annexure" in its title.`;
    }
    return this.annexureFile
      ? `"${name}" will be generated with Annexure (${this.annexureFile.Title}).`
      : `"${name}" will be generated with Annexure.`;
  }

  get objectOptions() {
    const names = new Set(
      this.documentTemplateRows.map(
        (row) => row.Template__r.x360dc__SObject_Name__c
      )
    );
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
      ? {
          criteria: [
            { fieldPath: "Project__c", operator: "eq", value: this.projectId }
          ]
        }
      : undefined;
  }

  // ---------- state shown in the template ----------

  get reportId() {
    return this.isPickMode
      ? this.pickedReportId
      : this.reportUrl.match(REPORT_ID_PATTERN)?.[1];
  }

  get isPickMode() {
    return this.reportMode === "pick";
  }

  get modeVariant() {
    return {
      pick: this.isPickMode ? "brand" : "neutral",
      url: this.isPickMode ? "neutral" : "brand"
    };
  }

  get disabled() {
    return {
      tower: !this.projectId,
      documentType: !this.towerId,
      template: !this.documentType,
      report: !this.objectName,
      generate:
        this.isRunning ||
        !(this.towerId && this.templateId && this.recordIds.size)
    };
  }

  get placeholder() {
    return {
      tower: this.projectId ? "Search Towers..." : "Select a Project first",
      documentType: this.towerId ? "--None--" : "Select a Tower first",
      template: this.documentType ? "--None--" : "Select a Document Type first",
      report: this.objectName ? "--None--" : "Select an Object first"
    };
  }

  get stepClass() {
    const css = (done) => (done ? "step-number done" : "step-number");
    return {
      one: css(this.towerId),
      two: css(this.templateId),
      three: css(this.recordIds.size)
    };
  }

  get loadError() {
    return (this.documentTemplates.error ?? this.reports.error)?.body?.message;
  }

  get percent() {
    return Math.round(
      ((this.progress.versionIds.length + this.progress.failed) /
        this.job.total) *
        100
    );
  }

  get progressText() {
    const text = `${this.progress.versionIds.length} of ${this.job.total} documents generated`;
    return this.progress.failed
      ? `${text}, ${this.progress.failed} failed`
      : text;
  }

  // Salesforce builds the zip itself when a download URL lists several ContentVersion Ids.
  // All generated documents go into one zip, or into several zips of 400 for a very large run.
  // The Tower's annexure file is added once, after the generated documents.
  get downloads() {
    const ids = this.isRunning ? [] : [...this.progress.versionIds];
    if (ids.length && this.job.annexureVersionId) {
      ids.push(this.job.annexureVersionId);
    }
    const links = [];
    for (let start = 0; start < ids.length; start += FILES_PER_ZIP) {
      const chunk = ids.slice(start, start + FILES_PER_ZIP);
      links.push({
        label:
          ids.length > FILES_PER_ZIP
            ? `Download zip (documents ${start + 1}-${start + chunk.length})`
            : "Download zip again",
        url: `/sfc/servlet.shepherd/version/download/${chunk.join("/")}`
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
    this.loadRecordIds();
    if (!row.Annexure__c) {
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
      this.showToast(
        "Could not read the annexure",
        error.body?.message ?? error.message,
        "error"
      );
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
        this.showToast(
          "Could not read the report",
          error.body?.message ?? error.message,
          "error"
        );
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
    try {
      // The annexure is fixed at the start, so changing the selection during the run does not affect the zip.
      const annexureVersionId = this.selectedRow.Annexure__c
        ? this.annexureFile?.LatestPublishedVersionId
        : undefined;
      const result = await generateDocuments({
        templateId: this.templateId,
        recordIds: [...this.recordIds]
      });
      this.job = { ...result, annexureVersionId };
      // eslint-disable-next-line @lwc/lwc/no-async-operation
      this.pollTimer = setInterval(
        () => this.checkProgress(),
        POLL_INTERVAL_MS
      );
    } catch (error) {
      this.isRunning = false;
      this.showToast(
        "Documents were not generated",
        error.body?.message ?? error.message,
        "error"
      );
    }
  }

  async checkProgress() {
    try {
      this.progress = await getProgress({ jobId: this.job.jobId });
      const isFinished =
        this.progress.versionIds.length + this.progress.failed >=
        this.job.total;
      this.pollCount++;
      if (isFinished) {
        this.stopPolling();
        this.showToast(
          "Documents generated",
          this.progressText,
          this.progress.failed ? "warning" : "success"
        );
        // Start the zip download without a click. A larger run has several zips, which stay as links.
        if (this.downloads.length === 1) {
          window.location.assign(this.downloads[0].url);
        }
      } else if (this.pollCount >= MAX_POLLS) {
        this.stopPolling();
        this.showToast(
          "Still generating",
          "Check the InstantDocs Manager records for the rest.",
          "warning"
        );
      }
    } catch (error) {
      this.stopPolling();
      this.showToast(
        "Could not read the progress",
        error.body?.message ?? error.message,
        "error"
      );
    }
  }

  stopPolling() {
    clearInterval(this.pollTimer);
    this.isRunning = false;
  }

  showToast(title, message, variant) {
    this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
  }

  disconnectedCallback() {
    clearInterval(this.pollTimer);
  }
}
