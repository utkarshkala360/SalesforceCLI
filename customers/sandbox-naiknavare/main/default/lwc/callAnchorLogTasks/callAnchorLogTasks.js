import { LightningElement, api, wire } from "lwc";
import { refreshApex } from "@salesforce/apex";
import getTasks from "@salesforce/apex/CallAnchorLogTasksController.getTasks";

const COLUMNS = [
  {
    label: "Subject",
    fieldName: "url",
    type: "url",
    typeAttributes: { label: { fieldName: "subject" }, target: "_self" }
  },
  { label: "Status", fieldName: "status" },
  { label: "Due Date", fieldName: "dueDate", type: "date-local" },
  { label: "Assigned To", fieldName: "owner" },
  { label: "Related To", fieldName: "relatedTo" }
];

// Lists the Tasks whose CallAnchor Log lookup points at this record (Salesforce offers no
// standard related list for a custom lookup on Task).
export default class CallAnchorLogTasks extends LightningElement {
  @api recordId;
  columns = COLUMNS;
  rows = [];
  error;
  loaded = false;
  wired;

  @wire(getTasks, { logId: "$recordId" })
  load(result) {
    this.wired = result;
    const { data, error } = result;
    if (data) {
      this.rows = data.map((task) => ({
        id: task.Id,
        url: `/lightning/r/Task/${task.Id}/view`,
        subject: task.Subject || "(no subject)",
        status: task.Status,
        dueDate: task.ActivityDate,
        owner: task.Owner?.Name,
        relatedTo: task.What?.Name
      }));
      this.error = undefined;
      this.loaded = true;
    } else if (error) {
      this.rows = [];
      this.error =
        error.body?.message || error.message || "Unable to load Tasks.";
      this.loaded = true;
    }
  }

  get title() {
    return `Tasks (${this.rows.length})`;
  }
  get hasRows() {
    return this.rows.length > 0;
  }
  get empty() {
    return this.loaded && !this.error && !this.rows.length;
  }

  refresh() {
    return refreshApex(this.wired);
  }
}
