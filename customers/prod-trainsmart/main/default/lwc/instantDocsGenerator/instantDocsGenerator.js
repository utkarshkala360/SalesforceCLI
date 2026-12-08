import { LightningElement, api, wire } from "lwc";
import { CloseActionScreenEvent } from "lightning/actions";
import getTemplatesByGroup from "@salesforce/apex/InstantDocsGeneratorController.getTemplatesByGroup";
import generateDocuments from "@salesforce/apex/InstantDocsGeneratorController.generateDocuments";
import getDocumentStatuses from "@salesforce/apex/InstantDocsGeneratorController.getDocumentStatuses";
import sendForSignature from "@salesforce/apex/InstantDocsGeneratorController.sendForSignature";
import getSigner from "@salesforce/apex/InstantDocsGeneratorController.getSigner";

const POLL_INTERVAL_MS = 3000;
const FINAL_STATUSES = ["Completed", "Failed"];

export default class InstantDocsGenerator extends LightningElement {
  @api recordId;

  step = "group";
  templatesByGroup = {};
  selectedGroup;
  selectedTemplateIds = [];
  documents = [];
  documentManagerIds = [];
  isLoading = false;
  isSending = false;
  signerName;
  signerEmail;
  signatureRequestId;
  error;
  pollTimeout;

  @wire(getTemplatesByGroup)
  wiredTemplates({ data, error }) {
    if (data) {
      this.templatesByGroup = data;
    } else if (error) {
      this.error = this.reduceError(error);
    }
  }

  disconnectedCallback() {
    clearTimeout(this.pollTimeout);
  }

  get isGroupStep() {
    return this.step === "group";
  }

  get isTemplateStep() {
    return this.step === "template";
  }

  get isOrderStep() {
    return this.step === "order";
  }

  get orderedTemplates() {
    const labels = new Map(
      this.templateOptions.map((option) => [option.value, option.label])
    );
    return this.selectedTemplateIds.map((value, index) => ({
      value,
      label: labels.get(value),
      index,
      position: index + 1,
      isFirst: index === 0,
      isLast: index === this.selectedTemplateIds.length - 1
    }));
  }

  get isResultStep() {
    return this.step === "result";
  }

  get isOverlaySpinnerVisible() {
    return this.isSending || (this.isLoading && !this.isResultStep);
  }

  get contentDocumentIds() {
    return this.documents
      .filter((doc) => doc.contentDocumentId)
      .map((doc) => doc.contentDocumentId);
  }

  get isSignatureStep() {
    return this.step === "signature";
  }

  get isSignatureAvailable() {
    // Only allow signature when every document was generated successfully
    return (
      this.isResultStep &&
      !this.isLoading &&
      this.documents.length > 0 &&
      this.documents.every((doc) => doc.status === "Completed")
    );
  }

  get signatureDocuments() {
    return this.documents.filter((doc) => doc.contentDocumentId);
  }

  get finishedCount() {
    return this.documents.filter((doc) => FINAL_STATUSES.includes(doc.status))
      .length;
  }

  get progress() {
    return this.documents.length
      ? (this.finishedCount / this.documents.length) * 100
      : 0;
  }

  get isBackVisible() {
    return this.isTemplateStep || this.isOrderStep;
  }

  get groups() {
    return Object.keys(this.templatesByGroup).sort();
  }

  get templateOptions() {
    return this.templatesByGroup[this.selectedGroup] || [];
  }

  get isNextDisabled() {
    return this.isLoading || !this.selectedTemplateIds.length;
  }

  get isDoneDisabled() {
    return this.isLoading;
  }

  handleGroupSelect(event) {
    this.selectedGroup = event.target.value;
    this.selectedTemplateIds = [];
    this.step = "template";
  }

  handleTemplateChange(event) {
    // Keep the order already set for templates that stay selected, and add new ones at the end
    const selected = event.detail.value;
    this.selectedTemplateIds = [
      ...this.selectedTemplateIds.filter((id) => selected.includes(id)),
      ...selected.filter((id) => !this.selectedTemplateIds.includes(id))
    ];
  }

  handleNext() {
    this.step = "order";
  }

  handleMove(event) {
    const index = Number(event.target.dataset.index);
    const target = index + Number(event.target.dataset.offset);
    const ids = [...this.selectedTemplateIds];
    [ids[index], ids[target]] = [ids[target], ids[index]];
    this.selectedTemplateIds = ids;
  }

  handleBack() {
    this.error = undefined;
    const previousStep = {
      template: "group",
      order: "template",
      signature: "result"
    };
    this.step = previousStep[this.step];
  }

  handleClose() {
    this.dispatchEvent(new CloseActionScreenEvent());
  }

  async handleGenerate() {
    this.isLoading = true;
    this.error = undefined;
    this.step = "result";
    try {
      this.documents = await generateDocuments({
        recordId: this.recordId,
        templateIds: this.selectedTemplateIds
      });
      this.documentManagerIds = this.documents
        .filter((doc) => doc.documentManagerId)
        .map((doc) => doc.documentManagerId);
      await this.pollStatuses();
    } catch (error) {
      this.error = this.reduceError(error);
      this.isLoading = false;
    }
  }

  async pollStatuses() {
    if (!this.documentManagerIds.length) {
      this.isLoading = false;
      return;
    }
    const statuses = await getDocumentStatuses({
      documentManagerIds: this.documentManagerIds
    });
    const statusById = new Map(
      statuses.map((doc) => [doc.documentManagerId, doc])
    );
    this.documents = this.documents.map(
      (doc) => statusById.get(doc.documentManagerId) || doc
    );

    if (statuses.every((doc) => FINAL_STATUSES.includes(doc.status))) {
      this.isLoading = false;
      return;
    }
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    this.pollTimeout = setTimeout(() => {
      this.pollStatuses().catch((error) => {
        this.error = this.reduceError(error);
        this.isLoading = false;
      });
    }, POLL_INTERVAL_MS);
  }

  async handleSignatureStep() {
    this.step = "signature";
    try {
      const signer = await getSigner({ recordId: this.recordId });
      this.signerName = signer.name;
      this.signerEmail = signer.email;
    } catch (error) {
      this.error = this.reduceError(error);
    }
  }

  async handleSendForSignature() {
    const inputs = [...this.template.querySelectorAll("lightning-input")];
    if (!inputs.every((input) => input.reportValidity())) {
      return;
    }
    this.isSending = true;
    this.error = undefined;
    try {
      this.signatureRequestId = await sendForSignature({
        recordId: this.recordId,
        contentDocumentIds: this.contentDocumentIds,
        signerName: this.signerName,
        signerEmail: this.signerEmail
      });
    } catch (error) {
      this.error = this.reduceError(error);
    } finally {
      this.isSending = false;
    }
  }

  reduceError(error) {
    return error?.body?.message || error?.message || "Unknown error";
  }
}
