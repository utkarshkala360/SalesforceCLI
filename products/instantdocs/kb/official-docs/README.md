# Official 360 InstantDocs documentation

These are copies of the public knowledge base at https://360instantdocs.com/knowledge-base/, saved 2026-12-04 (the Installation guide says v1.26.0). Images and site boilerplate were removed.

**Our KB wins.** Where these guides disagree with `references/`, follow `references/` (decided 2026-12-04). Use these guides for standard, no-code features (setup, wizard, bulk, buttons, Flow action, add-in UI, File Sync) and as the client-facing description of how the product works.

| File | Covers |
| --- | --- |
| `installation-setup-guide.md` | Editions, install, License Manager, permission sets, template sharing rules, object support, Word add-in install, install troubleshooting, v1.24 upgrade note |
| `feature-user-guide.md` | App tabs, template records and versions, generation wizard, bulk generation, Document Manager, error logs, Manage Buttons, Flow action, custom related list, File Sync |
| `word-add-in-user-guide.md` | Add-in UI (Create / Preview / Live), field / condition / view / image actions, formatting filters, global variables, tag syntax quick reference |
| `excel-add-in-user-guide.md` | The same guide for Excel (.xlsx) templates. Mostly identical to the Word guide; it adds `calc` percentage and `$N` notes. |
| `document-management-storage-guide.md` | Where outputs are stored, versions, File Sync object setup and sync options |
| `sharepoint-file-sync-guide.md` | SharePoint consent: admin-consent URL or Global Admin sign-in; `TrimUrl` custom setting |
| `esignature-integration-guide.md` | Sending generated files manually with Dropbox Sign, DocuSign or Conga Sign (not Adobe Sign) |

The Flow & Apex guide was dropped as a duplicate of `feature-user-guide.md` §12, and the index page because it only lists the guides.

## Known errors in these guides

Don't copy these:

| Guide says | Correct (our KB) | Where |
| --- | --- | --- |
| `{FieldName}` is case-insensitive | Case-sensitive: write the exact API-name case | `references/03-engine-rules.md` §2, §11 |
| Templates must be built with the add-in | The add-in is the preferred mode; the scripted/CLI route is allowed when needed | `references/03` §11, `references/05` §4 |
| `Active_Version_Id__c` takes the ContentDocument ID | It takes the **ContentVersion** Id (`068…`) | `references/03` §1, §8, §11 |
| `x360dc_x360_Document_Manager__c`, `x360dc_Template__c`, namespace `x360InstantDocs__` (related-list example) | `x360dc__X360_Document_Manager__c`, `x360dc__Template__c`, namespace `x360dc` | `references/03` §1 |
| Lookups / views "up to 5 levels" | 5 levels of **parent lookups** in the add-in dropdown; child loops are one level only | `references/03` §3 |
| Flow action named "Create Document Managers" (Flow guide) and "Create X360 Document Manager" (Feature guide) | Search "Document Manager" in Flow Builder and check the name in the org | `references/05` §8 |

These guides don't cover `x360dc.DocumentGeneration.dispatch`, `listOfWrapper`/`listOfObjectFields`, `{#Pages}` or `{:appendPdf}`. For those, see `references/03` and `source-docs/x360dc-dev-spec-wrappers-images-merge.md`.
