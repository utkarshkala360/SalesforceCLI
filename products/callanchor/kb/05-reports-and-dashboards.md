# 05 · Reports and dashboards

The standard Call Anchor report pack and dashboard. Start every new customer's reports from here.

Built from the deployed metadata on 2026-12-10:

| Folder | State | Use as template? |
| --- | --- | --- |
| `customers/prod-wunderbar/main/default/{reports,dashboards}/CallAnchor/` | Live. Newest and widest set: 19 reports, 2 dashboards (`Call_Anchor`, `Call_Anchor_Presales`) | **Yes**, for `CallAnchorWebhookService` customers |
| `customers/prod-manish-minerals/main/default/{reports,dashboards}/CallAnchor/` | Live. 13 reports, 1 dashboard | **Yes**, for `CallAnchorWebService` (older webhook) customers |
| `customers/--dev-utkarsh--/main/default/{reports,dashboards}/CallAnchor/` | First prototype on a Lead-only custom report type | **No.** See [Legacy prototype](#legacy-prototype-dev-utkarsh) |

---

## 0. Before building anything: read the customer's Call Anchor class

Reports can only show what the webhook writes. Each customer's class is different: other objects, other fields, other follow-up logic. So read that customer's class end to end before you copy any template. Find it in the README's Customers table, or with `ls customers/<customer>/main/default/classes/ | grep -i callanchor`. Then answer each question below from the code, not from the template.

| # | Question | Where to look in the class | What it changes in the reports |
| --- | --- | --- | --- |
| 1 | Which Task fields does it write, and from which payload key? | Field maps (`ACTIVITY_FIELDS`), `putValue(activity, '<Field>', …)`, direct assignments | Columns, groupings and filters. A field the class never writes is blank, so don't report on it |
| 2 | Which objects are calls linked to? | Match queries (`FROM Lead/Opportunity/Account/Enquiry__c`), and where it sets `WhatId` vs `WhoId` | The "Linked To" grouping (formula on `LEAD`/`OPPORTUNITY`, or a "Related To Type" field). Also whether a custom report type on one object would miss calls |
| 3 | Does it create a record when nothing matches? Behind which flag? | `insert … record` / `enquiry`, flags such as `CREATE_LEAD_WHEN_NOT_FOUND` | Whether "Not linked" can exist; new-record reports (e.g. Leads with source `360 CallAnchor`) |
| 4 | Who owns the Task? | Agent phone → User lookup, fallback owner | Group by owner (`ASSIGNED`) or by agent name; whether a default owner will soak up unmapped agents |
| 5 | How is a follow-up stored? | Follow-up insert: `TaskSubtype`, Call ID suffix, status, which date fields it gets | The call-only and follow-up filters, and the date field the follow-up reports use |
| 6 | Which call types are logged, and how are they mapped? | Call-type maps (`CALL_TYPES`, `TASK_CALL_TYPES`, `CALL_TYPE_LABELS`) | Missed/Rejected reports. Standard `CallType` differs per customer, so always use `Call_Anchor_Call_Type__c` |
| 7 | Where do the disposition and note go? | `CallDisposition` vs `Call_Anchor_Disposition__c` / `Call_Anchor_Outcome__c`, note field | The Call Result grouping and the note column |
| 8 | Which duration and start-time fields? | `CallDurationInSeconds` vs `Call_Anchor_Duration_Seconds__c`; `Task_Time__c` vs `Call_Anchor_Call_Started_At__c` | Talk-time formulas, date axis, dashboard Date filter |
| 9 | What else does it write that people may want to slice by? | Team member, brand, location fields on the Task or the parent | Extra groupings and dashboard filters (e.g. `Team_Member__c`, owner role per brand) |
| 10 | Which feature flags are on in prod? | `@TestVisible private static Boolean …` | Whether the data a report needs exists at all |
| 11 | When were fields added, and was there a backfill? | `git log` on the class and fields; `backups/<customer>/` | Older Tasks may have blanks; say so in the report description |

Write down what you find in `customers/<customer>/docs/callanchor/reports.md`: a field map (§1 format), the linked objects, the follow-up rule and owner vs agent. Then build. If the class and the org disagree (for example, a field is in the code but missing from the org), stop and check with the user before building reports on it.

### What the two templates' classes do

| | Wunderbar `CallAnchorWebhookService` | Manish Minerals `CallAnchorWebService` |
| --- | --- | --- |
| Matches calls to | Opportunity, then unconverted Lead (`WhoId` for Lead/Contact, `WhatId` otherwise) | Account (Company), then `Enquiry__c` (always `WhatId`, never `WhoId`) |
| No match | Task with no link ("Not linked"). New Lead only if `CREATE_LEAD_WHEN_NOT_FOUND` is true (off) | Creates an `Enquiry__c` (record type `New_Customer`) |
| Start / duration | `Task_Time__c`, `CallDurationInSeconds` | `Call_Anchor_Call_Started_At__c`; both `CallDurationInSeconds` and `Call_Anchor_Duration_Seconds__c` |
| Disposition / note | `CallDisposition` (outcome), `Remarks__c` (255; full note in Description) | `Call_Anchor_Disposition__c` (label), `Call_Anchor_Outcome__c`, `Call_Anchor_Disposition_Note__c` |
| `CallType` mapping | missed and rejected → `Inbound` | missed → `Inbound`, rejected → `Outbound` |
| Follow-up | Separate Task, `TaskSubtype = Task`, keeps the call's fields | Task with `TaskSubtype = Call`, Call ID `<callId>-followup` |
| Extra dimensions | Owner role = brand (Mindseed / Foundree / Vishwajyot / Presales); caller name and number | `Team_Member__c` (from agent mobile), `Related_To_Type__c` (Account / Enquiry) |
| Writes to parent | Next follow-up date and time on Lead/Opportunity (`UPDATE_NEXT_FOLLOW_UP`) | Team member on the Enquiry |

---

## 1. How a call shows up in reports

Every report reads **Task** records written by the webhook. There's no custom call-log object.

- **Call Task:** one per call. `TaskSubtype = Call`. `Call_Anchor_Call_Id__c` = the app's call ID.
- **Follow-up Task:** created when the agent schedules a callback in the disposition. How you tell it apart depends on the webhook:

| | `CallAnchorWebhookService` (Wunderbar) | `CallAnchorWebService` (Manish Minerals) |
| --- | --- | --- |
| Follow-up Task subtype | `Task` | `Call` (same as the call) |
| Follow-up marker | `TASK_SUBTYPE = Task` and `Call_Anchor_Callback_Scheduled_At__c` not blank | `Call_Anchor_Call_Id__c` contains `-followup` (ID is `<callId>-followup`) |
| Call-only filter | `TASK_SUBTYPE = Call` | `TASK_SUBTYPE = Call` **and** `Call_Anchor_Call_Type__c` not blank (follow-ups have no call type) |

### Field map

Use the token in the column for the customer's webhook. Field tokens are for the standard **Activity** report type.

| Concept | Wunderbar token | Manish Minerals token | Notes |
| --- | --- | --- | --- |
| Call ID | `Activity.Call_Anchor_Call_Id__c` | same | Use it to count calls: `Unique` aggregate |
| Call start (date axis) | `Activity.Task_Time__c` ("Start Time", an existing Wunderbar field) | `Activity.Call_Anchor_Call_Started_At__c` | Webhook writes `call.startedAt`. **Never use CreatedDate**: retries and backfills shift it |
| Call type | `Activity.Call_Anchor_Call_Type__c` | same | Restricted picklist: `Outgoing`, `Incoming`, `Missed`, `Rejected`. Missed = incoming call not picked up (rang out, or the caller hung up while ringing); Rejected = incoming call the agent explicitly declined. Definitions: `01-how-it-works.md` |
| Duration (seconds) | `CALLDURATION` (standard `CallDurationInSeconds`) | same | 0 for missed and unanswered calls; rejected calls can carry a 1-second placeholder. Exclude by call type, not only by duration |
| Call result / disposition | `CALLDISPOSITION` (standard `CallDisposition`) | `Activity.Call_Anchor_Disposition__c` | Outcome the agent picks in the app |
| Disposition note | `Activity.Remarks__c` (255 characters; the full note is in Description) | `Activity.Call_Anchor_Disposition_Note__c` | |
| Agent (app user) | `Activity.Call_Anchor_Agent_Name__c` | same | Name as typed in the Call Anchor portal. Can be blank |
| Task owner (Salesforce user) | `ASSIGNED` | same | Agent mapped via User phone. Role: `OWNER_ROLE` |
| Callback date | `Activity.Call_Anchor_Callback_Scheduled_At__c` | same | |
| Caller name / number | `Activity.Call_Anchor_Caller_Name__c`, `Activity.Call_Anchor_Caller_Number__c` | (not present) | Shows who was called when no record matched |
| Linked record | `LEAD`, `OPPORTUNITY` (via formula, see §4) | `Activity.Related_To_Type__c` (existing picklist: Account / Enquiry) | |
| Who / What | `WHO_NAME`, `WHAT_NAME` | same | Standard first two detail columns |

**Group by owner or by agent?** Wunderbar groups by Task owner (`ASSIGNED`), because owners are mapped reliably and the dashboard filters by owner role (brand). Manish Minerals groups by `Call_Anchor_Agent_Name__c`. Use the owner when every agent is mapped to a Salesforce user. Use the agent name when some aren't mapped, or when calls land on a shared owner.

---

## 2. Rules every report follows

1. **Report type:** standard `Activity` with these params, so it covers tasks only, open and closed, across the whole org:
   ```xml
   <params><name>closed</name><value>all</value></params>
   <params><name>type</name><value>t</value></params>
   <params><name>co</name><value>1</value></params>
   <reportType>Activity</reportType>
   <scope>organization</scope>
   ```
   Don't build a custom report type on Lead (as the prototype did). It drops calls on Opportunities, Accounts and unmatched numbers. Most Wunderbar calls are on Opportunities or not linked at all.
2. **Base filter:** `Call_Anchor_Call_Id__c notEqual ""` on every report. That's what makes a Task a Call Anchor Task.
3. **Calls vs follow-ups:** add the call-only or follow-up filter from §1. Never mix them in one count. The one exception is "Calls by User and Date", which shows both as separate columns.
4. **Date range:** `timeFrameFilter` on the call start field (or on the callback date for follow-up reports) with `INTERVAL_CUSTOM` and no dates, meaning all time. The dashboard Date filter sets the period. Don't hardcode `LAST_N_DAYS`. State it in the description: "All dates; the dashboard Date filter (…) sets the period."
5. **Counting calls:** on summary reports, aggregate `Unique` on `Call_Anchor_Call_Id__c` and point the dashboard chart at it. Record Count can double-count when a call Task is retried or re-linked.
6. **Talk time in minutes:** a summary formula with `scale` 2, labelled "(Minutes, decimal)", so 1.50 means 1 min 30 s:
   ```xml
   <aggregates>
       <calculatedFormula>CALLDURATION:SUM / 60</calculatedFormula>
       <datatype>number</datatype>
       <developerName>FORMULA1</developerName>
       <isActive>true</isActive>
       <isCrossBlock>false</isCrossBlock>
       <masterLabel>Total Talk Time (Minutes, decimal)</masterLabel>
       <scale>2</scale>
   </aggregates>
   ```
   Average: `CALLDURATION:AVG / 60`, with `CALLDURATION greaterThan 0` and call type `notEqual Missed,Rejected`. Zero-second calls would drag the average down.
   - **The denominator is connected calls only, not total calls:** average = total seconds of connected calls ÷ number of connected calls ÷ 60. Missed calls, rejected calls and unanswered outgoing calls (duration 0) are out of both the sum and the count. Example: 10 calls, 4 connected for 2, 3, 4 and 5 min → average 14 ÷ 4 = 3.50 min, not 14 ÷ 10 = 1.40 min. Total talk time is 14 min either way.
   - Keep both filters. Rejected calls can carry a 1-second placeholder duration, so `duration > 0` alone would let them in.
   - `AVG` counts Tasks, not unique Call IDs. A call with two Tasks would count twice (rare: the same call ID updates its existing Task).
   - Verified on 2026-12-29 in every customer's `CA_Avg_Talk_Time_By_Agent_Minutes` (prod-wunderbar, prod-manish-minerals, prod-elegant-altima, --prod-hr-org--, --dev-utkarsh--).
7. **Test data:** exclude test agents (`Call_Anchor_Agent_Name__c notEqual "Alex Agent"` on Manish Minerals).
8. **Descriptions are required.** Say what is counted, call or follow-up, which date field, and any exclusions. Dashboard footers repeat the important caveat ("Distinct call IDs", "Top 20 shown").
9. **Naming:** folder `CallAnchor`, API name `CA_<What>_By_<Dimension>`, label `CA - <What> by <Dimension>`. Segment packs get a prefix: `CA_Presales_*` / `CA Presales - …`.
   Some API names say `Last_7_Days` but cover all dates (`CA_Outgoing_Calls_Last_7_Days`, `CA_Incoming_Calls_Last_7_Days`). They're kept because dashboards reference them. New customers should use `CA_Outgoing_Calls_By_Agent` / `CA_Incoming_Calls_By_Agent`.

---

## 3. Key reports (core pack)

Every customer gets this pack. The base filters from §2 are always on and aren't repeated below. "Group" is the owner or the agent, as chosen in §1.

| # | API name | Label | Format | Groupings | Measure | Extra filters | Dashboard widget |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `CA_Outgoing_Calls_Last_7_Days` | CA - Outgoing Calls | Summary, details | Group | Record Count | call-only, type = Outgoing | Metric "Outgoing Calls" |
| 2 | `CA_Incoming_Calls_Last_7_Days` | CA - Incoming Calls | Summary, details | Group | Record Count | call-only, type = Incoming | Metric "Incoming Calls" |
| 3 | `CA_Total_Talk_Time_Minutes` | CA - Total Talk Time (Minutes) | Summary, no details | Call type | `FORMULA1` = SUM/60 | call-only, type ≠ Missed,Rejected | Metric "Total Talk Time (Minutes)" |
| 4 | `CA_Outgoing_Calls_By_Date` | CA - Outgoing Calls by Date | Summary, details | Call start (Day) | Record Count | call-only, type = Outgoing | Line |
| 5 | `CA_Incoming_Calls_By_Date` | CA - Incoming Calls by Date | Summary, details | Call start (Day) | Record Count | call-only, type = Incoming | Line |
| 6 | `CA_Missed_Calls` | CA - Missed Calls by Owner/Agent | Summary, no details | Group | Unique Call ID | call-only, type = Missed | Bar |
| 7 | `CA_Rejected_Calls` | CA - Rejected Calls by Owner/Agent | Summary, no details | Group | Unique Call ID | call-only, type = Rejected | Bar |
| 8 | `CA_Talk_Time_By_Agent_Minutes` | CA - Talk Time by Owner/Agent (Minutes) | Summary, no details | Group | `FORMULA1` = SUM/60 | call-only, type ≠ Missed,Rejected | Bar |
| 9 | `CA_Avg_Talk_Time_By_Agent_Minutes` | CA - Avg Talk Time by Owner/Agent (Minutes) | Summary, no details | Group | `FORMULA1` = AVG/60 | call-only, duration > 0, type ≠ Missed,Rejected | Bar |
| 10 | `CA_Calls_By_Call_Result` | CA - Calls by Call Result | Summary, details | Disposition | Unique Call ID | call-only, disposition not blank | Bar (top 20) |
| 11 | `CA_Calls_By_Linked_To` | CA - Calls by Linked Record | Summary, details | Linked To (§4) | Unique Call ID | call-only | Bar |
| 12 | `CA_Followups_By_Date` | CA - Open Follow-ups by Date | Summary, details | Callback date (Day) → Group | Record Count | follow-up only, `CLOSED = 0` | Grouped bar |
| 13 | `CA_Followups_By_Agent` | CA - Follow-ups by Agent and Date | Summary, details | Agent → Open/Closed → Callback date | Record Count | follow-up only, agent not blank (unlocked, so a user can pick one agent) | Stacked bar + metric |

Date fields used: call reports use the call start field. Reports 12 and 13 use `Call_Anchor_Callback_Scheduled_At__c` as their own time frame.

## 3b. Per-user daily matrix pack (Wunderbar, Dec 2026)

Managers asked for "what did each person do each day". These are matrix reports with `showDetails=false`, grouped down by `ASSIGNED` → call start (Day). Open the report for the day-by-day view; the dashboard shows the per-user totals as stacked bars.

| API name | Across | Measure | Filters |
| --- | --- | --- | --- |
| `CA_Calls_By_User_And_Date` | `CDF1` "Activity" (§4) | Record Count | `1 AND (2 OR (3 AND 4))`: Call ID; subtype Call **or** (subtype Task **and** callback set). Calls and follow-ups together |
| `CA_Talk_Time_By_User_And_Date` | Call type | `FORMULA1` SUM/60 | call-only, type = Outgoing,Incoming |
| `CA_Call_Result_By_User_And_Date` | `CALLDISPOSITION` | Record Count | call-only. Blank results get their own column |

### Segment pack: `CA_Presales_*`

> Replaced and deleted on Wunderbar prod (2026-12-31) by the `CA_PS_Lead_*` / `CA_PS_Opp_*` packs behind `Call_Anchor_Presales`; see §7. Kept here as the pattern for a role-segmented copy.

These are copies of the three matrix reports with two changes:
- An extra filter, `OWNER_ROLE contains Presales`.
- An extra first `groupingsAcross`, `CDF2` "Linked To" (Lead / Opportunity / Not linked).

Use this pattern for any team or brand that wants its own view. In the boolean filter, AND the role condition onto the existing logic: `(1 AND (2 OR (3 AND 4))) AND 5`.

---

## 4. Reusable formulas and buckets

**Activity (connected / not connected / follow-up):** a row-level formula, `customDetailFormulas`, Text type.
```
IF(TASK_SUBTYPE = "Task", "Follow-up Created",
  IF(OR(ISPICKVAL(Activity.Call_Anchor_Call_Type__c, "Outgoing"), ISPICKVAL(Activity.Call_Anchor_Call_Type__c, "Incoming")),
     TEXT(Activity.Call_Anchor_Call_Type__c) & IF(CALLDURATION > 0, " - Connected", " - Not Connected"),
     TEXT(Activity.Call_Anchor_Call_Type__c)))
```
Values: `Outgoing - Connected`, `Outgoing - Not Connected`, `Incoming - Connected`, `Incoming - Not Connected`, `Missed`, `Rejected`, `Follow-up Created`. "Connected" means duration > 0. On the older webhook, identify follow-ups by Call ID (`-followup`) instead of `TASK_SUBTYPE`.

**Linked To:** a row-level formula, Text type. Use it where there's no "Related To Type" field.
```
IF(NOT(ISBLANK(LEAD)), "Lead", IF(NOT(ISBLANK(OPPORTUNITY)), "Opportunity", "Not linked"))
```

**Open / Closed:** a picklist bucket on `STATUS`.
- `Open` = Not Started, In Progress, Waiting on someone else, Deferred.
- `Closed` = Completed.

Use `useOther=true` so new statuses still show up. Sort the grouping `Desc` so Open comes first.

---

## 5. The dashboard

One dashboard per customer, `CallAnchor/Call_Anchor`, titled "Call Anchor". It's a dynamic grid 12 columns wide.

- `dashboardType`: `SpecifiedUser`. The running user is a customer admin who can see every agent's Tasks. A Manager-level running user hides other teams' calls. Pick an admin who isn't going to leave, because the dashboard breaks if that user is deactivated.
- Description: what's on the dashboard and what each filter matches.

### Filters (up to 5)

| Filter | Field on every component | Options |
| --- | --- | --- |
| **Date (Call Start Time)** | call start field. For follow-up components, Manish Minerals maps it to the callback date; Wunderbar keeps the call start, which follow-up Tasks also carry | TODAY, YESTERDAY, THIS_WEEK, LAST_WEEK, LAST_N_DAYS:7, THIS_MONTH, LAST_MONTH, LAST_N_DAYS:30, THIS_QUARTER, LAST_QUARTER, THIS_YEAR |
| Team / brand | `OWNER_ROLE` (`contains`), or `Activity.Call_Anchor_Agent_Name__c` (`contains`) | The customer's role keywords or agent first names |
| Owner | `ASSIGNED` (`equals`) | User names or role names |

Every component lists its `dashboardFilterColumns` **in the same order as the `dashboardFilters`**. Filters that sit on the report's own field must be on a field the report can use: give each report the call start field and `ASSIGNED` as columns, or as groupings.

### Layout (row index, column, height × width)

| Row | Widgets |
| --- | --- |
| 0 (h 6) | Metric ×3 or ×4, each 4 or 3 wide: **Outgoing Calls** (#1, RowCount) · **Total Talk Time (Minutes)** (#3, FORMULA1) · **Incoming Calls** (#2) · *(optional)* **Follow-ups** (#13). `metricLabel` = "Period: Date filter" |
| 6 (h 7) | Line ×2, each 6 wide: **Outgoing Calls By Date** (#4) · **Incoming Calls By Date** (#5) |
| 13 (h 6) | Bar ×2: **Missed Calls by …** (#6) · **Rejected Calls by …** (#7). Summary column: Unique Call ID. Footer: "Distinct call IDs" |
| 19 (h 8) | Bar ×2: **Talk Time by … (Minutes)** (#8) · **Average Talk Time by … (Minutes)** (#9). Footer on the average: "Per call with duration above zero; excludes missed/rejected" |
| 27 (h 9) | Bar ×2: **Calls by Call Result** (#10, top 20) · **Calls by Linked Record** (#11) |
| 36 (h 8, w 12) | Grouped bar: **Open Follow-ups by …** (#12), grouped by callback date, then owner/agent |
| 44+ (h 9, w 12) | *(optional, matrix pack)* Stacked bars, grouped `ASSIGNED` + across: **Calls and Follow-ups by User** · **OG / IG Talk Time by User (Minutes)** · **Call Result by User** · **Follow-up Tasks: Open vs Closed by Agent** |

Segment dashboard (`Call_Anchor_Presales`): Date filter only, and the three `CA_Presales_*` stacked bars, each 12 wide and 9 high, grouped `ASSIGNED` + `CDF2`.

Chart widgets that show talk time use `chartSummary` `FORMULA1`. Call counts use `Unique` + `Activity.Call_Anchor_Call_Id__c`. Metric widgets use `RowCount`.

---

## 6. Building the pack for a new customer

1. Do §0: read the customer's class and write `customers/<customer>/docs/callanchor/reports.md`.
2. Pick the template whose class is closest. Copy its reports into `customers/<customer>/main/default/reports/CallAnchor/`. Rewrite every field token, the linked-record grouping and the follow-up filter from your §0 notes. Drop any report whose data the class doesn't write. Add reports for any extra dimensions it does write.
3. Check that each field exists in the org and that recent Tasks hold values (SOQL on the last 7 days of Tasks with `Call_Anchor_Call_Id__c != null`). Don't create new fields just for reports if a webhook field already holds the value.
4. Choose owner or agent grouping (§1). Replace test-agent exclusions with the customer's own.
5. Copy the dashboard. Set `runningUser` and the filter options (roles, agents, owners) to the customer's values. Remove widgets whose report you didn't ship.
6. Check against a dry run, then deploy with `node scripts/sync/deploy.mjs customers/<customer>/main/default/reports/CallAnchor customers/<customer>/main/default/dashboards/CallAnchor` (prod: with `--yes`, after the user confirms). Leave out `--test-level` for metadata-only deploys to prod.
7. Run each report via `/analytics/reports/<id>?includeDetails=false` and check that it returns rows. Open the dashboard with each Date option.
8. Retrieve the folders and diff them against the files. The org adds `<dateGranularity>Day</dateGranularity>` to every grouping and returns booleans as `0`/`1`. Keep what the org returns so later diffs stay clean.

## 7. Gotchas

- Report and dashboard `description` max 255 characters (the deploy fails otherwise). Appending notes to every description can push long ones over. A regex on the first `<description>` hits the `FORMULA1` aggregate's description before the report's.
- Lead-only customers (Elegant Altima): drop "Calls by Linked Record" (one bar). Use a `LeadList` report on `LEAD_SOURCE = 360 CallAnchor` grouped by `CREATED_DATE` instead (don't also list `CREATED_DATE` as a column). Keep it off the dashboard if there's an Agent filter, since Lead has no agent field to map it to.
- Report XML on custom report types: see `03-troubleshooting.md`. In short: `$` tokens, no Phone buckets, matrix reports with `showDetails=false` still need one `<columns>` entry, and a column can't repeat a grouping field.
- Standard `CallType` holds only Inbound / Outbound / Internal, and each class maps missed and rejected calls differently: Wunderbar stores both as `Inbound`; Manish Minerals stores rejected as `Outbound`. Always report on `Call_Anchor_Call_Type__c`, never on `CallType`.
- Use a Unique Count of Lead ID ("unique leads") only on Lead-only customers. Where calls land on Opportunities or are unmatched, count unique calls instead (Wunderbar decision).
- A dashboard Date filter only narrows a report's own time frame. Leave reports on all dates, or the filter can't widen them.
- Missed/rejected calls go to whichever user the webhook resolves as the owner. If agent phones aren't mapped, they pile up on the default owner. Check `Call_Anchor_Phone_Mapping` before blaming the report.
- Orgs that also run 360 CTI (`tdc_cti`) may log Call Anchor calls into the CTI fields instead of `Call_Anchor_*` fields (HR Org: `tdc_cti__Source__c = 'Call Anchor'`, `tdc_cti__Call_Type__c`, date on `DUE_DATE`). Filter on the source, never on call type alone, because CTI calls share the field. See `customers/--prod-hr-org--/docs/callanchor/reports.md`.
- Hidden report/dashboard folders shared to named users: a deploy by a user outside the share list validates the reports but fails the dashboard with `INSUFFICIENT_ACCESS: insufficient access rights on cross-reference id`. Deploy as a user with Manage on the folder.
- Some orgs (HR Org) give a new report an API name generated from its label, ignoring the file name. After the first deploy, list the org names (`sf org list metadata -m Report --folder <folder>`) and rename the local files to match. Otherwise each redeploy creates duplicates.
- **Filter by Lead or Opp fields (stage, created date):** the generic `Activity` report type exposes only the Opp's `STAGE_NAME` (through Related To). It has no Lead fields through Name, no custom Lead/Opp fields, and no custom fields of the assigned user (so `User.CallAnchor_Department__c` can't be a filter; use `OWNER_ROLE`). A Task formula can't read Lead or Opp fields through WhoId / WhatId. Build those reports on the standard `OpportunityActivity` / `LeadActivity` report types instead (tokens `STAGE_NAME`, `Opportunity.<field>`, `Lead.<field>`; name columns `OPPORTUNITY_NAME` / `LAST_NAME` instead of `WHAT_NAME` / `WHO_NAME`). Calls with no Lead or Opp then drop out, so keep an `Activity`-based overview dashboard too. Wunderbar (Dec 2026): `Call_Anchor_School` (Opps) and `Call_Anchor_Presales` (Leads + Opps), reports `CA_School_*`, `CA_PS_Lead_*`, `CA_PS_Opp_*`, team locked by `OWNER_ROLE` contains / notContain Presales.
- Lightning dashboard limits seen in prod: **5 filters**, 20 components, title 40 characters, report name 40 characters. Each component's `dashboardFilterColumns` can map a filter to a different field, e.g. one "Created Date" filter on `Lead.Created_date_by_Mind_Seed__c` for Lead cards and `Opportunity.Created_date_by_Mind_Seed__c` for Opp cards.
- One report can feed several cards when their filters are identical: a Metric card shows the grouped report's grand total (Outgoing tile + Outgoing by Date; Total Talk Time + Talk Time by Owner + OG / IG by User).
- When generating dashboards, replace only the dashboard-level `<title>` / `<description>` after `</dashboardGridLayout>`. Each card has its own `<title>` ("Period: Date filter").
- Joined reports have at most 5 blocks, and filters on block-specific fields (message channel, owner) must be set in each block.
- Managed package (`04-managed-package.md`): reports and dashboards are mandatory there and stay Task-based. If the package moves calls to a custom object, this pack must be rebuilt on that object.

## Legacy prototype (dev-utkarsh)

`customers/--dev-utkarsh--/.../reports/CallAnchor/` is the first draft, built on the custom report type `Activities_with_Leads_Call_Anchor` (Lead → Activities). Don't copy it:

- It sees only Lead-linked Tasks.
- It uses custom `Call_Anchor_Duration_Seconds__c` instead of standard `CALLDURATION`.
- Several reports hardcode `LAST7`, or filter on `CreatedDate` / Subject text ("Incoming Call").
- Some have auto-generated suffixes (`_4RE`, `_Ayf`, `_EUB`), and `CA_Incoming_Calls_By_Date_Last_7_Days_4RE` is actually labelled *Outgoing*.
- Its dashboard has no filters and runs as a user from another org.

One idea from it is still useful: **CA - Disposition Unique Leads** (Unique Count of `Lead$Id` grouped by disposition). It suits a Lead-only customer who asks "how many distinct leads reached each outcome". Note that it counts historical dispositions, not each Lead's latest one.
