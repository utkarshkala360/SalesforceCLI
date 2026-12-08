# Hero FinCorp — Conga → 360 SmartDocs (InstantDocs) Template Playbook

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

A self-contained guide for recreating Conga Word templates as **360 SmartDocs / InstantDocs**
templates in Salesforce. Hand this file to a teammate (or paste it into their Claude Code session /
drop it in the repo as `CLAUDE.md`) so they can work the same way without re-discovering the rules.

> **How to use this with a fresh Claude:** give Claude (1) this playbook, (2) the Conga source `.docx`,
> (3) the rendered PDF "truth", (4) the `App form Conga Queries.docx` (authoritative field names), and
> (5) connect it to the sandbox org. Then ask it to build/validate the template. See §9.

---

## 1. What we're doing & why
Hero FinCorp used **Conga** for document generation. Conga is down, so they are migrating to the
**360 SmartDocs** managed package (namespace `x360dc`), whose templating engine is called **InstantDocs**.
The task: recreate each Conga Word template as an InstantDocs template with **exact formatting fidelity**
(the client treats even a 0.1% layout change as a rejection), converting all Conga IF-conditions and
merge logic into InstantDocs syntax.

## 2. Orgs & base object (NEVER guess these)
| Template | Sandbox / org | Notes |
|---|---|---|
| Individual Application Form | **HeroUAT2** = `hfclcorp--hfcuat` | field schema source for this form |
| KFS / Loan Kit | `herosb` / `hfcuat` = `hfclretail--hfcuat` | earlier work |
| **Never** use `myorg` for anything Hero | | `myorg` is the marketing-templates org |

- **Parent/base object for generation = `Opportunity`** (same flow as KFS / Loan Kit).
- Templates are stored as `x360dc__Template__c` records; the merge engine is the invocable
  `x360dc__DocumentGeneration`, triggered from a Flow.

## 3. InstantDocs merge syntax (quick reference)
| Purpose | Syntax |
|---|---|
| Field on the base object | `{Field__c}` |
| Parent lookup field | `{Account.Field__c}` , `{Relationship__r.Field}` |
| Person-account field | `{Account.Field__pc}` |
| Child loop (1 level) | `{#Rel__r} … {/Rel__r}` |
| Filtered loop | `{#Type__c == "Co-Applicant"} … {/}` |
| Negation / "if empty" | `{^Field__c} … {/}` |
| Radio (tick box) | `{Radio(field,'value','box')}` |
| Checkbox | `{Checkbox(field,'yesno')}` |
| Date format | `{Field__c | formatDate:'DD-MM-YYYY'}` |
| **Apex data-set loop** | `{#X360ID.<jsonKey>} {innerKey} … {/X360ID.<jsonKey>}` |

**Apex data-set (`X360ID`) pattern:** an Apex class returns a JSON object wrapper; its keys become loops
you reference as `{#X360ID.<key>}`. The fields *inside* are the JSON keys (camelCase), e.g. the
amortization schedule `{#X360ID.RPS}{instlNo}…{/}`, or the owned-property address table
`{#X360ID.ownedPropertyAddresses}{propertyOwnerName}{address}{city}…{/}`. Use this wherever a nested
object/address collection is needed that a plain child loop can't reach.

## 4. HARD CONSTRAINTS — the expensive lessons (read this twice)
These are the rules that, if broken, cause silent blanks or a **"general exception"** on review/generate:

1. **Only parent + ONE level of child from the base object.** NO grandchildren.
   `Account.Addresses__r`, or a nested `{#Addresses__r}` inside `{#Guarantor_Co_Applicants__r}`, are
   **invalid** — InstantDocs cannot reach a child-of-a-child.
2. **A data-set loop (`{#X360ID…}`) CANNOT be nested inside a relationship loop
   (`{#…__r}`).** This throws a **general exception**. Keep data-set loops at the top level only.
3. **Standard name fields do NOT merge:** `Account.Name`, `FirstName`, `LastName` come back blank.
   Use a custom field instead (on this form: `{Account.Name_for_sanction_letter__c}`).
   `PersonEmail`, `PersonMobilePhone`, `Salutation`, and any custom `__c`/`__pc` field DO merge.
4. **A lookup/reference field renders the record Id,** not the name. Always use `{Lookup__r.Name}`
   (e.g. `{Relationship_Officer__r.Name}`, not `{Relationship_Officer__c}`).
5. **Empty optional sections:** do NOT replicate Conga's "IF RowCount=0 → hide" logic. InstantDocs
   renders a child/data-set loop with 0 rows as a **blank table with column headers**, which is what
   Hero wants. Just leave the loop; delete the Conga section-hiders.
6. **Conga duplicate text boxes:** Conga templates often carry two overlapping text-box copies of the
   same field with different quote encodings (`'` vs `&#x27;`), causing doubling ("[person] [person]",
   "Mr. ☑☑"). The **table-flow copy may not render while the floating text-box copy does** — verify in
   the preview which one shows before deleting either.
7. **Tick boxes → `Radio(...)`/`Checkbox(...)`.** **Photos/signatures → leave blank.**
   **Inline Conga IFs → convert to live conditionals** (`{#f=="v"}…{/}` / `{^f}…{/}`).

## 5. Data model — Individual Application Form (HeroUAT2)
```
Opportunity                       ← base object
 ├─ AccountId → Account           ← Person Account = the applicant (person data lives here)
 ├─ Guarantor_Co_Applicants__r → Guarantor_Co_Applicant__c
 │     ├─ Customer__c → Account   ← guarantor's person/entity data (Customer__r.* )
 │     └─ Type__c = "Co-Applicant" | "Guarantor";  Co_Applicant_Applicant__c = "Individual" | "Entity"
 ├─ Credit_Facilities__r → Credit_Facility__c   (loan amount/ROI/tenure, Secuerd_unsecured__c, purpose)
 └─ Customer_References__r → Customer_Reference__c
Address__c  ← child of Account / Guarantor (NO direct Opportunity lookup)
Credit_Application__r  ← back-lookup from a child record UP to its Opportunity
```
- Because `Address__c` hangs off Account/Guarantor (grandchild of Opportunity), addresses are delivered
  via the **Apex `X360ID` data set**, not a relationship loop. Guarantor addresses that would need
  nesting are **not currently solvable** without a separate top-level data-set key per guarantor, or
  using the guarantor's own flat address text fields (`Customer__r.OVDAddress__c`, etc.).
- An Opportunity field referenced *inside* a child loop resolves against the child and comes back blank;
  reach back up with the back-reference: `{Credit_Application__r.Requested_Loan_Amount__c}`.

## 6. Build & validate methodology
1. **Read the Conga `.docx` AND the rendered PDF together** before touching anything — the PDF is the
   layout truth; the docx has the merge logic (incl. `IF «RowCount»="0"` section-hiders stored as
   `instrText`, and `{{TableStart:Group}}…{{TableEnd}}` loops).
2. **Enumerate EVERY data cell**, not just the ones with sample values — blanks, "NA", and static text
   must be converted too. A numeric-only recheck misses them.
3. **Map each field against the LIVE org schema.** Use `App form Conga Queries.docx` (the authoritative
   e-sign Loan Kit SOQL) to confirm exact API names — it is the source of truth, not the Conga labels.
4. **Validate every tag in its 1-level loop context** — a tag inside `{#Credit_Facilities__r}` must be a
   Credit_Facility field (or a `Credit_Application__r.*` back-ref), not an Opportunity field.
5. **Final checklist before handoff:** well-formed XML; loop opens == closes; 0 nested data-set loops;
   0 grandchild relationships; 0 lookup-Id fields; all `__pc` as `Account.*__pc`; render a preview and
   eyeball red "irrelevant data" (leftover Conga field-code fragments) — strip those.

## 7. Process & security rules (non-negotiable)
- **Git commit + push BEFORE any Salesforce deploy.**
- **Never create SF fields/objects without explicit permission** — first try to map to existing fields.
  (Creating data **records** for testing is fine.)
- **Sandbox only** (`herosb` / `hfcuat` / `HeroUAT2`). Never `myorg` for Hero.
- Only CREE *product* code goes to Git — not org customizations.

## 8. Test data
- Build a test record with **all** fields populated so the preview actually shows data (an empty record
  looks like a broken template). Example anchor record used: Opportunity `UBL-189101` (Individual,
  applicant + 1 co-applicant + 1 facility + 2 references).
- Populate via an anonymous-Apex script that sets picklist/text/date fields on the Account, Opportunity,
  Guarantor_Co_Applicant__c, and inserts Customer_Reference__c / sets Credit_Facility purpose. (A
  generator approach is in the session scratchpad — `gen_populate.py` → `populate.apex`.)

## 9. What to actually hand your teammate (the share bundle)
1. **This playbook** (`Hero_SmartDocs_Template_Playbook.md`) — the rules. Optionally rename to
   `CLAUDE.md` in whatever repo/folder they run Claude Code from, so their Claude auto-loads it.
2. **A worked example:** the finished InstantDocs template `App_Form_Individual_SmartDocs_v2.docx`
   PLUS the Conga source `App_Form_Individual_02_Nov_2026.docx` and the rendered PDF — so Claude can see
   input → output.
3. **`App form Conga Queries.docx`** — authoritative field names.
4. **Sandbox access** to HeroUAT2 (so their Claude can pull live schema and deploy/preview).
5. (Optional) the build/validate Python (`build_final.py`, `build_v1.py`, `validate_ctx.py`) if they
   want the automated transform rather than hand-editing `word/document.xml`.

> If something here conflicts with what the live org or InstantDocs shows, **the org wins** — these
> notes reflect what was true at build time; re-verify field names and limits before relying on them.
