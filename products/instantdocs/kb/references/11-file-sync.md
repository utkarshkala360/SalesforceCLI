# 11 · 360 File Sync (external storage) [Official docs]

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` applies. Everything here comes from the official guides (`../official-docs/document-management-storage-guide.md`, `sharepoint-file-sync-guide.md`, `feature-user-guide.md` §13–16). None of it has been tried in a client org yet; verify in a sandbox first.

File Sync ships inside the 360 InstantDocs app (it was the separate "360 File Sync" app before v1.24). It syncs Salesforce files on chosen objects to external storage, with folders created per record, and can delete the Salesforce copy after syncing. It uses its own **FileSync credits** (shown in the License Manager).

## Platforms

Google Drive, Microsoft OneDrive, SharePoint, Microsoft Teams, AWS S3, Box, SFTP. All connect with the same sign-in flow from App Config → **File Sync Setup → Storage Setup**.

## Setup

1. Assign the permissions (Getting Started tab → File Sync Setup lists the steps) and pick the **default (primary) storage**.
2. **Connect the drive**: choose the provider, sign in, grant permissions. You return to Salesforce, and Storage Setup shows the connection and session status.
3. **Object Setup → New**: pick the object (Account, Opportunity, …) → Next.
4. **Folder Setup**: Primary Key Field (Record ID or Name), optional Folder Naming Convention, Sync Preferences (e.g. Notes and Attachments) → Next.
5. **Sync Setup**:
   - **Sync Records**: also sync existing records.
   - **Sync All Records** or a **Custom Range** (start and end date).
   - **Delete Synced Files**: deletes Attachments, Notes & Attachments and Files (ContentDocument) from Salesforce once synced, for the records in that run only.
6. Check the summary (object, folder name, unsynced file count) and **Save**. The setup runs once and creates the folders in the drive; synced files appear in the record's related section.

Sync is two-way: edits in the drive come back to the record.

## SharePoint consent

Requirements: any user other than the Global Administrator needs the **SharePoint Administrator** role. When such a user signs in, a record named **`TrimUrl`** must exist in the **`FSCustomization`** custom setting; it disables the explicit consent prompt.

| | Option 1: admin-consent URL | Option 2: Global Admin signs in |
| --- | --- | --- |
| Consent | A Global Administrator opens the admin-consent URL (in `sharepoint-file-sync-guide.md`) and approves for the whole tenant. Replace `<TENANT_ID>`; set `state` to `https://login.salesforce.com` for production orgs (`https://test.salesforce.com` for sandboxes). | The Global Admin signs in to SharePoint from the Salesforce app, accepts all permissions, and logs out |
| Site access | The signing-in user has SharePoint Administrator + **Full Control** on the site (they can open it in the SharePoint UI) | A SharePoint Administrator shares the site with Full Control |
| Verify | Sign in from Salesforce → File Sync Setup → Storage Setup: site and session status show | Same |
| Best when | The admin can't or won't sign in to the app | The admin can sign in to the Salesforce app |

## Cautions (our rules apply)

- **Delete Synced Files is destructive.** Anything that reads those Salesforce files breaks: e-sign apps, our own Apex (e.g. template assets looked up via ContentDocumentLink, Call Anchor recordings), flows, reports. On a prod org, list what uses Files on that object and get the client's written OK before enabling it. Never enable it on the `x360dc__Template__c` object.
- Folder and object setup is "one-time"; agree the folder naming convention with the client first.
- Treat Salesforce Files as the source of truth (the official guide says the same).
- Consent URLs grant tenant-wide Microsoft Graph scopes (`Sites.FullControl.All`, `Files.ReadWrite.All`, …). The client's Microsoft admin must approve; don't run it yourself.
