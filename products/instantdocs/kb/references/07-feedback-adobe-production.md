# 07 · Client feedback, e-signature, permissions, production

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

## 1. Evaluating client feedback (Gate D)

When the user pastes client feedback and says "evaluate, don't change anything, keep the plan ready":

1. Go through it **point by point**: what they said → what it means → evidence from the org/code (read-only checks
   are fine) → action.
2. Turn each action into a plan row: # · item · effort · depends on.
3. List only the questions that block a plan item.
4. Offer to draft the reply in the user's voice. Make **no** org changes until the user picks plan items.

Go Au Pair (2 Dec 2026) — feedback and the evaluation that was accepted:

| Client point | Evaluation | Plan item |
|---|---|---|
| A staff user generated the CCSA after they granted permissions | Good; but capture exactly what they granted | Permission set "<PFX> 360 InstantDocs User" so production is one step |
| Account date stamp on every press, overwrite OK | One field update in the existing Apex; ask: on click (Conga) or after success? Is the field audited (audit rows could block the pre-check)? | Stamp, after answers |
| "Didn't see the validation check" | It is built (same message); their record passed | Show it on a record that fails the pre-check |
| Can it send to Adobe Sign? Two-step OK this week | Yes via the installed Adobe Sign package; evidence says Conga leaves a **draft** | "Prepare Adobe Sign agreement" step (draft with PDF + recipients + settings) |
| How do we get the Word plug-in? | Word → Insert → Get Add-ins → 360 InstantDocs (confirm the listing name with the product team), sign in to the sandbox, **view only** — its Publish/Update would overwrite the built template. Or send `templates_live` | Mapping sheet instead of add-in review |
| They will check field by field and test Adobe end to end before production | A mapping sheet (old tag → new tag → source) saves them most of the effort; warn about real e-mails in QA | Mapping sheet; test signers with own e-mails |

Found later by a read-only check (worth checking after any client test): the staff user's run left the two part
PDFs and their manager rows (the engine owns those files; the user-mode delete failed silently) → plan item
"clean-up in system mode".

## 2. E-signature phase (Adobe Acrobat Sign, `echosign_dev1`)

Other providers: Dropbox Sign, DocuSign and Conga Sign all read the generated file straight from the record's Files /
Notes & Attachments and return the signed PDF there. Steps are in `../official-docs/esignature-integration-guide.md`.
If a DOC/DOCX doesn't show in the eSign picker, generate PDF. Adobe Sign isn't covered there; use this section.

Parity means reproducing the old tool's e-sign parameters on an agreement record:

| Conga parameter | Agreement setting |
|---|---|
| `ESRecipient1/2` from queries (OpportunityContactRole Role = 'Au Pair' / IsPrimary) | Recipients, signing order (Au Pair = signer 1, primary contact = signer 2) |
| `ESAgreementName` | Name ("Child Care Services Agreement for {Account} {Opp number}") |
| `ESMessage` | Message (fixed text + account + intake address + owner) |
| `ESDataMappingId` | Data mapping (writes signed values back) |
| `ESOpportunityId` / `ESAccountId` | Lookups on the agreement |
| `ESCustomField` / `ESCustomFieldValue` | Custom field (e.g. `Document_Type__c = CCSA_MCF (HFS-210)`) |
| `ESRemindRecipient`, `ESSignatureType` | Reminder schedule, e-signature type |
| the generated PDF | Agreement attachment/document |

- Check in the org whether the old tool **sends** or leaves a **draft**: compare agreement dates with attachment
  dates (Go Au Pair: CCSA attached day 1, staff added the pro-rata PDF day 5, signed day 6 → draft).
- The template keeps the e-sign text tags (printed from wrapper values in the original font/size); verify the
  fields land in the right places on a test agreement.
- Test only with signers whose e-mails are yours (sandboxes hold real addresses).
- Things staff add by hand (the pro-rata/vacation table) are not part of the button; automate only if asked
  (needs their workbook).

## 3. Field stamps and side effects

Before adding a stamp the old tool did (e.g. `Account.Dt_Time_CCSA_EchoSign_Lst_Generated__c = NOW()`): list the
triggers/flows/field-audit on that object, decide stamp-on-click vs after success with the client, and note that a
parallel run doubles the stamp writes.

## 4. Permissions

- Users need: Apex class access (service classes), the LWC (via the app/page), read on the template object and the
  manager object, access to the records/reports the wrappers read, and InstantDocs package permission sets.
- Package permission sets [Official docs]: **`X360_InstantDocs_Admin`** (configure, templates, buttons, error logs)
  and **`X360_InstantDocs_User`** (generate, bulk, view documents). Assign them through InstantDocs Setup →
  Permission Set Assignment or the CLI. Users log out and back in afterwards.
- **Template Sharing Rule**: the User permission set has Read on `x360dc__Template__c` but no View All, so the
  standard wizard shows no templates until a criteria-based rule (`IsActive__c = TRUE`, Read Only) shares them with a
  public group or role. Custom launchers that look templates up in system mode (Go Au Pair `Config`) don't need it,
  but the wizard, Quick Action and bulk tab do.
- Bundle exactly what the client granted in testing into one permission set; ship it with the release. In this repo
  our permission set grants only our new classes and fields; package permission sets are assigned separately
  (`products/instantdocs/README.md`).

## 5. Production readiness checklist

- [ ] Apex test classes, ≥75% coverage org-wide, passing in the sandbox
- [ ] Deployment package: Apex, LWC, WebLinks, layout lines (not whole layouts from the sandbox), permission set
- [ ] InstantDocs installed at the same version and **authorised** in production (License Manager → Authorize & Sync)
- [ ] `X360_InstantDocs_User` / `_Admin` assigned; Template Sharing Rule in place; objects enabled in Salesforce
      Object Support; Remote Site Setting `x360InstantDocs` active [Official docs]
- [ ] Upgrading from ≤1.23 to ≥1.24: rename the app and logo by hand in App Manager ("360 File Sync" entry) [Official docs]
- [ ] Templates created + published in production from `templates_live` (ids differ per org: code finds by Name)
- [ ] Static assets uploaded (cover PDF with the exact Title)
- [ ] Reports/queries the wrappers use exist in production with the same API names
- [ ] E-sign settings verified (if in scope); test signers only
- [ ] Old tool: parallel or retired — the client decides; never remove it as part of this deployment unless told
- [ ] Change log for the client: what differs from the old output and why; how to roll back
- [ ] Mapping sheet + test evidence (DocGen numbers, diffs) handed over

## 6. Hero-specific production notes (for clients with an existing controller)

- Templates published from the CLI at the user's explicit request when the Word add-in didn't work on their machine;
  backup JSON before each publish; rollback = set the previous version id.
- Clients may ask to keep only the active template version: back up, then delete old versions.
- A colleague edited the same controller in Setup during the work → retrieve + diff right before every deploy,
  commit both versions.
