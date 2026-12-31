# 05 · Data model: objects, key fields, how they link

What each package object holds and how to read it. The complete field list (types, picklist values, package descriptions) is [`06-field-reference.md`](06-field-reference.md). Modules and automation are in [`04-package-overview.md`](04-package-overview.md).

Prefix: every object and field below is `tdc_tsw__…` unless it says `x360I__`. Observed values come from Utkarsh - Dev (629 SMS History rows) and Wunderbar prod (~138,000 rows), aggregate queries on 2026-12-30.

## Map

```mermaid
erDiagram
    Message_Template__c ||--o{ Scheduled_Sms__c : "SMS_Template__c"
    Message_Template__c ||--o{ Message__c : "SMS_Template__c"
    Folder__c ||--o{ Message_Template__c : "Folder__c"
    Scheduled_Sms__c ||--o{ Message__c : "Scheduled_SMS__c (only if kept)"
    Message__c ||--o{ Message__c : "Message__c (reply -> sent message)"
    Message__c ||--o{ Message_Url__c : "SMS_History__c"
    Message__c ||--o{ SMS_Unsubscribes__c : "Message__c"
    SMS_APP_Number__c ||--o{ SMS_APP_Number__c : "Org_SMS_Config__c (user -> org number)"
    Drip_Campaign__c ||--o{ Drip_Campaign_Action__c : steps
    Drip_Campaign__c ||--o{ Drip_Member__c : members
    Drip_Member__c ||--o{ Drip_Execution__c : "one per step"
    Drip_Execution__c ||--o{ Message__c : "Drip_Execution__c"
    Survey__c ||--o{ Question__c : questions
    Question__c ||--o{ Answer__c : answers
    Answer__c ||--o{ AnswerAction__c : actions
    Answer__c }o--|| Question__c : "Next_Question__c"
    Survey__c ||--o{ Survey_Response__c : responses
    Group_Chat__c ||--o{ Group_Chat_Participant__c : participants
    iAgent__c ||--o{ iAgent_Engagement__c : engagements
    iAgent__c ||--o{ SMS_APP_Number__c : "Assigned_iAgent__c"
```

The "parent" record (Lead, Contact, Account, Opportunity, Case, Campaign) is linked two ways on most objects: a typed lookup (`Lead__c`, `Contact__c`, `Opportunity__c`, …) **and** a generic pair `Related_Object__c` (object API name) + `Related_Object_Id__c` (record Id). Custom objects only get the generic pair. **Report or query on the generic pair** if a customer sends from custom objects.

## 1 · Messaging core

### SMS History `Message__c`

One record per message, in or out, on every channel. 106 fields. Report types: "SMS History" plus one per lookup (with Lead, Contact, Account, Opportunity, Case, Campaign, Template, Drip Member, …).

**Direction:** record type `Outgoing`, `Incoming` or `VoiceMail`. `Name` holds the same word (`'Outgoing'` / `'Incoming'`), and the package's own formulas test `Name`, so either works in SOQL.

| Group | Fields | Notes |
| --- | --- | --- |
| Content | `Message_Text_New__c` (label "Message", 2000), `Translated_Message__c`, `Template_JSON__c`, `Media_Payload__c`, `Short_Text__c`, `Language__c` | `Message_Text_New__c` is the text. There's no `Message_Text__c` on this object |
| Numbers | `Sender_Number__c` (your number), `ToNumber__c` (customer's number), `toNumberApi__c` (phone field it came from, e.g. `MobilePhone`), `toNumberLabel__c` | For incoming, `Sender_Number__c` is still **your** number and `ToNumber__c` the customer. `Sender_Number_Formula__c` / `ToNumber_Formula__c` strip `+` and keep the last 9 digits (for matching) |
| Channel and source | `Channel__c` (SMS, MMS, WhatsApp, WhatsApp: Personal, Facebook, Instagram, Viber, LINE, WeChat, KAKAOTALK, LinkedIn, WebChat, Voicemail), `Source__c` | `Source__c` values seen: `Report` (SMS From Reports), `GlobalSMSSender` (automation / Scheduled SMS insert), `Conversation View`, `Detail Page`, `OpportunityList View` / `Opportunity List View` (both spellings), `SMSComposing`, `Incoming Alert`, `Mobile - WhatsApp Personal` (WhatSync), blank on incoming |
| Status | `Status__c` (free text, 100), `Delivered__c`, `Read__c`, `Error_Code__c`, `Error_Message__c`, `Provider_Response__c` | See "Status values" below |
| Status formulas | `Delivery_Status__c` = Read / Delivered / Sent / Undelivered (from `Delivered__c`, `Read__c`, `Error_Code__c`); `Read_Status__c`, `Incoming_Status__c`, `Delivered_SMS__c` (icon) | Use `Delivery_Status__c` in reports for a clean 4-value status |
| Parent record | `Lead__c`, `Contact__c`, `Account__c`, `Opportunity__c`, `Case__c`, `Campaign__c`, `Related_Object__c`, `Related_Object_Id__c`, `Related_Object_Id_URL__c` (link), `Sender_Name__c` (name of the parent record) | In dev, 622 of 629 rows were on Opportunity, 7 on Lead |
| Thread links | `Message__c` (self-lookup), `Scheduled_SMS__c`, `SMS_Template__c`, `Drip_Campaign__c`, `Drip_Member__c`, `Drip_Execution__c`, `Survey_Response__c`, `Question__c`, `Group_Chat__c`, `Chat_Transcript__c`, `iAgent_Engagement__c`, `VoiceTemplate__c` | On an incoming reply, `Message__c` = the outgoing message it answers. For a typed reply that's simply the **latest** outgoing to that number (see 03) |
| WhatsApp ids | `MessageId__c`, `WA_MessageId__c`, `ContextId__c` (quoted message id from Meta), `WA_Unique_Id__c`, `WA_Unique_Key__c` (WhatSync / Chrome extension), `WhatsApp_Profile_Name__c`, `WhatsApp_Reaction_Code__c`, `WhatsApp_Session_Id__c` | `ContextId__c` filled on an incoming = customer tapped a button (see 03) |
| Timing | `Message_Time__c` (actual send/receive time), `Message_Time_Stamp__c` (formula: Message_Time else CreatedDate), `Reply_Time_in_Mins__c` | `Reply_Time_in_Mins__c` uses `TIMEVALUE`, so it **ignores the date**: a reply the next day gives a wrong (even negative) value |
| Attachments | `File_Ids__c`, `File_Ids_All__c`, `Attachments_Ids__c`, `Number_Of_Attachments__c`; formulas `File_Attachments__c`, `Attached_Files_c__c`, `Community_Attached_Files_*` | Files are ContentDocument Ids, comma-separated |
| Links | `Url__c`, `UrlLink__c`, `Clicks__c`, `First_Click__c`, `Last_Click__c` | Detail per link is in Message Url |
| Opt-out | `SMS_Opt_Out_In__c` (Opt-Out / Opt-In) | Set on an incoming when its text matched a Subscribe/Unsubscribe keyword |
| Ownership of incoming | `Related_Incoming_Owner__c` (Outgoing Owner / Parent Record Owner / Last Message Owner) | Rule used to pick the owner of an incoming message |
| Auto-created records | `isLeadCreated__c`, `isCaseCreated__c`, `Task_Created__c` + `Task_Id__c`, `Event_Created__c` + `Event_Id__c`, `Is_Keyword_Based__c` | Keyword rules (Generate Lead, Create Case) |
| Other | `Batch_Job_ID__c`, `Scheduled_Job_ID__c`, `Transaction_Id__c` (one id per send transaction, shared with Scheduled SMS and SMS Log), `Message_Segment__c` (SMS parts), `OTP__c`, `Location__c` (received location), `Important__c`, `DE_Enable__c` | |

**Status values.** `Status__c` is free text written by the provider callbacks, so it isn't consistent:

| Seen in | Values |
| --- | --- |
| Dev (WhatsApp) | `Delivered` 161, `Failed` 348, `Send` 63, blank 57 (all incoming) |
| Wunderbar prod | `Delivered` 61,111, `Failed` 60,957, `read` 7,808, `Send` 4,190, `Pending` 208, `Edited` 136, `deleted` 2, blank 3,471 |

Case varies (`failed`/`Failed`, `delivered`/`Delivered`). `read` is a WhatsApp read receipt, `Edited`/`deleted` are WhatsApp Personal edits. A message can have an error code and still say `Send`. To find failures, test `Error_Code__c != null`, not the status. For a clean status use the `Delivery_Status__c` formula.

**WhatsApp error codes seen** (`Error_Code__c`, dev): `131026` (number not on WhatsApp / can't receive) 228, `131049` (Meta limited marketing delivery) 103, `131056` (pair rate limit) 38, `132012` (template parameter format) 15, `132001` (template doesn't exist / not approved in that language) 1, `360006` (not a Meta code; meaning not documented) 3, `100` (invalid parameter) 1. Smart Retry handles 131049: [`../utilities/smart-retry-utility-fallback/`](../utilities/smart-retry-utility-fallback/README.md).

**Channel split in Wunderbar prod:** WhatsApp 119,236 out / 1,377 in; WhatsApp: Personal 10,827 out / 5,597 in; MMS 483 out; SMS 363 out. Bulk sends from reports (`Source__c = 'Report'`) were 103,166 rows.

### Scheduled SMS `Scheduled_Sms__c`

A pending send. Created by the bulk send screens (one per recipient), by the scheduler UI, by drips, and by our flows. `ScheduleSMSTrigger` sends it. Full behaviour: [`03-scheduled-sms-send-timing.md`](03-scheduled-sms-send-timing.md).

| Group | Fields |
| --- | --- |
| What to send | `SMS_Template__c` or `Message_Text__c` (+ `Text_Preference__c`), `Channel__c` (incl. `Sticky Channel` = reuse the channel last used with this contact *(inferred)*), `Voice_Drop__c`, `Question__c` (start an iText survey), `File_Ids__c`, `Document_Id__c` |
| To whom | `Lead__c`, `Contact__c`, `Account__c`, `Opportunity__c`, `Case__c`, `Campaign__c` (+ `CampaignMember_Status__c`, `CampaignMembersType__c`), `Object_Name__c`, `Related_Object_Id__c`, `Phone_Api__c` (phone field API name), `Selected_Column__c` |
| From | `Sender_Number__c`, `Sender_Number_Key__c` |
| When | `Scheduled_Time__c`, `Next_SMS_Send_Date__c`, `Last_SMS_Sent_Date__c`, `Schedule_Type__c` (Every day / week / month), `IsEveryDay__c`, `IsEveryMonth__c`, `End_Date__c`, `Timezone_Name__c`, `Timezone_Offset__c`, `Dark_Hour__c` (respect quiet hours; default on for system-generated sends) |
| Result | `Status__c` (Active / Cancelled / Success / Failed), `isSent__c`, `Error_Code__c`, `Error_Message__c` |
| Tracing | `Source__c` (same values as SMS History), `Source_Id__c`, `Source_RecordId__c`, `Transaction_Id__c`, `UpdateFor__c` (edit all records of one transaction or just this one), `Job_Id__c`, `Scheduled_JobId__c` |

Dev: 424 `Success`, 13 with blank status (never sent; see "stuck sends" in 03).

### SMS Template `Message_Template__c`

| Field | Meaning |
| --- | --- |
| `SMSBodyNew__c` (label "SMS Body", 2000) | Template text with merge fields |
| `Channel__c` (multi-picklist) | SMS/MMS, WhatsApp, Facebook, … A template can serve several channels |
| `Status__c` | Active / Automation (usable only by automation *(inferred)*) / Inactive |
| `ObjectName__c`, `Record_Type__c` | Object (and record type) the merge fields are for |
| `Folder__c` | SMS Folder (`Folder__c` object, no own fields) |
| `Content_Id__c` | Approved WhatsApp template id at the provider |
| `External_Template_Id__c`, `WB_Account_Id__c` | Provider template id; WhatsApp Business Account (WABA) the template lives on |
| `WhatsApp_Template_Header__c`, `WhatsApp_Template_Footer__c`, `CTA_Button__c` (JSON), `Media_URL__c`, `Menu_Option_Request__c` | WhatsApp template parts |
| `Custom_Merge_Tag__c` | Extra merge tags |
| `Next_SMS_Template__c`, `SMS_Survey__c` | Older survey chain |
| `x360I__Meta_Category__c` | MARKETING / UTILITY / AUTHENTICATION (Add-On I) |
| `x360I__Meta_Status__c` | APPROVED, PENDING, REJECTED, PAUSED, DISABLED, … as synced from Meta |
| `x360I__Rejection_Reason__c`, `x360I__Template_Data__c` | Meta's rejection text; full template JSON |

A template that's `Active` in Salesforce can still be `PENDING` or `REJECTED` at Meta (dev: 5 of 7 active templates were `PENDING`). Check `x360I__Meta_Status__c` before using a template in automation.

### Message Url `Message_Url__c`

One per tracked short link in a sent message: `Url__c` (original), `UrlLink__c`, `UniqueId__c` (short-link id), `Clicks__c`, `First_Click__c`, `Last_Click__c` (+ `_tz` text versions), `SMS_History__c`. Formulas pull the parent record from SMS History. Clicks can email the owner (`message_url_Alert`; users can turn it off with `User.Stop_Message_Url_Email_ALert__c`).

### Delivery Status `Delivery_Status__c`

Inbound delivery callback (`Status__c`, `Error_Code__c`, `Error_Message__c`, `Name` = message id *(inferred)*). `DeliveryStatusTrigger` copies it to SMS History and `DeleteDeliveryStatus` cleans these up, so the table is usually empty (dev: 0 rows).

## 2 · Numbers and configuration

### SMS APP Number `SMS_APP_Number__c`

Sender numbers. Three record types:

| Record type | Meaning | Key fields |
| --- | --- | --- |
| `OrgConfig` | A number the org owns (one per number) | `Number__c`, `Provider__c`, `Number_Type__c` (Longcode, Shortcode, …), `Status__c`, `Supported_Action_Types__c` (channels the number supports; blank = SMS + MMS), `WB_Account_Id__c` (WABA), `Sender_Id__c`, `Sender_Profile__c` (for compliance), `SMS_Keyword__c` (short codes), credits (`TotalCredit__c`, `UsedCredit__c`, `RemainingCredit__c`), `Link_Tracking__c`, `Only_For_Automation__c`, `Assigned_iAgent__c` |
| `UserConfig` | That number assigned to one user | `User_Id__c`, `User_Name__c`, `Org_SMS_Config__c` (→ the OrgConfig record), `Default_Sender_Number__c`, `Default_Sms_Owner__c`, `AutoForward_to_Mobile__c`, `Auto_Forward_Email__c`, `Email_Alert_To_Owner__c`, limits (`Limit__c`, `Limit_Option__c`, `Limit_For__c`). `Name` = `<UserId><Number>` |
| `AppConfig` | Org-level app record (no number) | `Key__c`, `Token__c`, `OrgId__c`, `Trial_Expire_Date__c`, `Total_License_For_Virtual_Number__c` |

Wunderbar prod: 4 OrgConfig numbers, ~35 UserConfig rows, 3 AppConfig. **Create and change these only in the SMS Setup UI** (`/lightning/n/tdc_tsw__SMS_Setup`). The trigger syncs them with 360's backend and the protected settings, and a CLI insert isn't known to do the same (see 01).

`Limit_For__c` codes (help text): 1 Detail Page button, 2 Conversation View, 3 Incoming Alert, 4 Automation, 5 Custom Development, 6 List View, 7 Campaign, 8 SMS From Report. Comma-separated, e.g. `1,2,3`. The same three limit fields exist on User.

### SmsConfig `SmsConfig__c`

One record per object enabled for messaging (`Name` = object API name).

| Field | Meaning |
| --- | --- |
| `Default_Phone_Api__c` | Phone field used by default. Wunderbar: Opportunity → `Mothers_Contact_No__c`, Lead → `Fathers_Contact_No__c`. Dev: Lead → `MobilePhone`, Opportunity → `Phone__c` |
| `Phone_Apis__c` | All phone fields the user can choose from |
| `NameFieldApiName__c` | Field shown as the record's name in threads |
| `Enable_Scheduler__c` | Scheduling allowed from this object |
| `TZ_Field_Reference__c` | Field holding the recipient's time zone |
| `Compliance_Template__c` | Templates that skip the compliance check |
| `Exclude_From_SOSL__c` | Leave out of the number search used to match incoming messages *(inferred)* |
| `WP_Fields__c` | Fields shown in the WhatsApp Chrome plugin |

If an incoming message doesn't attach to the right record, check this object first: the incoming number is matched against the phone fields configured here.

### SMS Setting `General_Setup__c`

A multi-purpose settings object. The record type says what a row is:

| Record type | `Type__c` | What a row holds |
| --- | --- | --- |
| `Keywords` | Subscribe, Unsubscribe, Generate Lead, Create Case, Rest | Keyword in `Value__c` (or `Name`) and the action. Dev and Wunderbar: 2 Subscribe, 3 Unsubscribe, 1 Generate Lead, 1 Create Case |
| `Number_Format` | — | Phone number format rules per country (11 rows in both orgs) |
| `Blacklisted_Number` | Blacklisted Number | Blocked numbers |
| `Field_Mapping` | Field Mapping | Field mapping for records created from incoming messages (Lead/Case) |
| `User_Setup` | Current User Setup | Per user (`User_ID__c`): signature (`User_Signature__c`, logo), out-of-office (date/time ranges, holidays, auto-response text, auto-forward) |
| `Custom_Setup` | — | Other key/value settings in `Value__c` / `Custom_Value__c` |
| `Prompt_Template` | — | AI prompt templates for iAgent |

### SMS Incoming Alert `SMSIncomingAlert__c` (list custom setting)

Key/value switches. `Name` = key, value in `Value__c` (some use the `Optout__c` / `Read__c` / `Reply__c` checkboxes or `Description__c`). Keys seen in dev:

| Key | Example value | Meaning *(inferred from the name)* |
| --- | --- | --- |
| `IncomingAlert_DefaultView` | Unread Messages | Default filter in Incoming Alert |
| `Automatic_Refresh_Time` | 3600 | Incoming Alert refresh, seconds |
| `Yellow_Color_Time`, `Red_Color_Time` | 60, 120 | Minutes before an unanswered message turns yellow / red |
| `Enable Audio on SMS` | true | Sound on incoming |
| `ReplyReadOptout` | checkboxes | Which actions Incoming Alert shows |
| `Show_Company_Logo_in_Sidebar` | true | |
| `NumberBasedSharing` | None | Share incoming by sender number |
| `UserTrigger` | Active | Turns the User trigger on/off |
| `MMS_Base_URL` | the org's My Domain URL | Base URL for MMS file links |
| `FieldToShowInFile` | Title,FileType,Size | |
| `stopUserConfigSync`, `Used_In_SMSTrigger`, `Library Id`, `Pardot`, `Key_ReplyFromUserPhone`, `SMS History OptOut For SpeedBooster` | | Internal switches |

Changing one is a prod data change. Back up the value first.

### Other settings

- **Unicode Characters** `Unicode_Characters__c` (list custom setting): characters to replace before sending (`Name` → `ReplaceWith__c`), e.g. smart quotes to plain quotes so an SMS stays GSM-7.
- **Spam & Block** `Spam_Block__c`: blacklist; `Value__c` holds the numbers.
- **Protected settings** (`OrgSMSConfig`, `UserSMSConfig`, `SMSGeneralSettings`, `Org_Config`, `SMSAPPFeatures`, `x360I__Whatsync_Config`): hold tokens, provider keys and features. Not visible to subscribers. Field names are in 06.

## 3 · Compliance and opt-out

| Where | What |
| --- | --- |
| `SMS_Unsubscribes__c` | One row per opt-out / opt-in: `Phone_Number__c`, `Sender_Number__c` (opt-out from this sender only) or `Org_Wide__c`, `Channel__c` (or `All`), `SMS_Opt_Out_In__c`, record links (Lead, Contact, Account, Opportunity, Case, `Object__c` + `RecordId__c`), `Message__c` (the incoming message that triggered it), `Sender_Profile__c`. Formulas `Phone_Number2__c` / `Sender_Number2__c` give digits only |
| `SMS_Opt_out__c` | Checkbox on Account, Contact, Lead, Opportunity, Case: opted out of everything |
| Keywords | `General_Setup__c` record type Keywords, Type Subscribe / Unsubscribe |
| Blacklist | `General_Setup__c` record type Blacklisted_Number, and `Spam_Block__c` |
| Dark hours | `Scheduled_Sms__c.Dark_Hour__c` |

Before a bulk send, exclude records with `SMS_Opt_out__c = true` and numbers in `SMS_Unsubscribes__c`. Never clear opt-out data in a data operation without explicit confirmation.

## 4 · Drip campaigns

| Object | Holds |
| --- | --- |
| `Drip_Campaign__c` | `Related_Object_Name__c` (object), `Event__c` (None / isCreated / isUpdated / isCreatedOrIsUpdate), `Criteria__c` + `Criteria_Formula__c` (entry criteria), `Field_Preference_For_Criteria__c` (start only when a specific field changes), `Keywords_to_Start__c`, `Keywords_to_Stop__c`, `Phone_API__c`, `Sender_Number__c`, `Send_By__c`, `isParentOwner__c` (owner of outgoing), `Status__c` |
| `Drip_Campaign_Action__c` | One step: `Order_Number__c`, `Channel__c` (SMS, WhatsApp, Voicemail, Email, Task, WebChat, WhatsApp: Personal, PrevDripCampaign), `SMS_Template__c` / `Message__c` / `Voice_Drop__c` / `Question__c`, email fields (`Subject__c`, `To/Cc/Bcc`, `Sender_Email_Address__c`), task (`TaskDetailJSON__c`), timing (`Schedule_days__c`, `Schedule_Hours__c`, `Schedule_Minutes__c`, `Schedule_Event__c`, `Schedule_Time__c`; formula `Schedule_Condition__c` reads them as text), `Criteria__c`, reply handling (`Response_Action__c`: Stop Drip, Jump Action, Execute the next Drip, …; `Jump_Action_Id__c`), link-click handling (`LinkTracking_Response_Action__c`), `Invoke_Drip__c`, `Next_Action__c`, `Status__c` |
| `Drip_Member__c` | A record enrolled: `Lead__c` / `Contact__c` / `Related_Object__c` + `Related_Record_Id__c`, `Phone_Api__c`, `Stage__c` (In Progress / Complete / Stuck / Failed), `Status__c`, `Source__c` |
| `Drip_Execution__c` | One step for one member: `Drip_Campaign_Action__c`, `Drip_Member__c`, `Schedule_Time__c`, `Status__c` (Succeed / Failed / Ready to proceed / Criteria Didnot Met), `IsResponseRecieved__c`, `To_Number__c`, `Sender_Number__c`, `Comment__c` (why it failed) |

Report types: Drip Members (with Contact, with Lead). For a stuck drip, query Drip Executions with `Status__c = 'Ready to proceed' AND Schedule_Time__c < NOW()`.

## 5 · iText (keyword surveys and chatbots)

| Object | Holds |
| --- | --- |
| `Survey__c` | `Keywords__c` (start keywords), `Object__c` (object for merge fields), `Active__c`, `Folder__c`, `Assigned_iAgent__c` |
| `Question__c` | `Question_Text__c`, `Question_Label__c`, `First_Question__c`, `Template__c`, `CTA_Button__c`, `Media_URL__c`, `Execution_Behaviour__c` (Before DML With / Without Future) |
| `Answer__c` | `Possible_Answers__c` (`||`-separated variants, e.g. `Coffee || cofee`), `Default__c` (fallback answer), `Next_Question__c`, `isLooping__c` |
| `AnswerAction__c` | Action on an answer: `Action_Type__c`, `Value__c` (JSON), `Status__c` |
| `Survey_Response__c` | One answer received: `Survey__c`, `Question__c`, `Answer__c`, `Response_Received__c` (text the customer sent), `Question_Sent__c`, `Answer_Summary__c`, record links, `Keyword_Based__c` |
| `SMS_Survey__c` + `Survey_Answers__c` | Older survey model built on templates (`Next_SMS_Template__c`). Kept for old orgs |

## 6 · Other modules

| Object | Holds |
| --- | --- |
| `Group_Chat__c` | `ChatID__c` (provider conversation id), `Sender_Number__c`, `Lead__c` / `Contact__c`, `Status__c` |
| `Group_Chat_Participant__c` | `Phone_Number__c`, `Participant_Member_Id__c` (Twilio member id), `Sender__c` (is our number), `Virtual_Number__c`, record links, `Status__c` (Inactive = opted out) |
| `ChatTranscript__c` | Web chat: `Chat_Conversation__c` (full text), `Chat_Start_Time__c`, `Chat_End_Time__c`, `Chat_Duration__c`, `Chat_Active__c`, `End_Chat_Template__c`, `Case__c` / `Contact__c` / `Lead__c` |
| `VoiceTemplate__c` (Voice Drop) | `Recording_URL__c`, `ContentDoc_ID__c` / `Document_ID__c`, `Duration__c`; formulas `Play_Recording__c` |
| `VTM_History__c` | One phone verification: `Phone__c`, `Phone_API__c`, `Phone_Verification_Result__c` (Valid / Invalid), `Carrier_name__c`, `Type__c` (mobile / landline), Lead/Contact |
| Lead / Contact fields | `Phone_Verification_Status__c` (Valid / Invalid), `Verified_Phone__c`, `Phone_Verify_Result_Msg__c`, `Type__c`, `Result__c`, `Phone_Status__c` (icon formula) |
| `iAgent__c` | AI agent: record type AgentForce (`Agent_Id__c`) or x360 AI (`System_Instruction__c`, `Prompt_Template_Name__c`), `Active__c` |
| `iAgent_Engagement__c` | Agent switched on for one conversation: `Engagement_Type__c` (Auto Message Reply / Auto Message Suggestion), `Communication_Source__c`, `SMS_APP_Number__c`, record links |
| `Conversation_AI_Analysis__c` + `History_Analyzed__c` | AI summary of a record's messages between `StartDate__c` and `EndDate__c` (`AI_Response__c`); History Analyzed links the analysis to each SMS History it read |
| `SMS_Logs__c` | Package exceptions: `ClassName__c`, `MethodName__c`, `Exception_Type__c`, `Exception_Message__c`, `Description__c`, `Transaction_Id__c`, `isEmail__c` |
| `x360I__WA_Login_History__c` | WhatSync session: `x360I__User__c`, `x360I__Scan_Number__c`, `x360I__LogIn__c`, `x360I__LogOut__c`, `x360I__Group__c` |
| User fields | `Limit__c`, `Limit_Option__c` (Daily / Monthly), `Limit_For__c`; `Stop_Incoming_Audio__c`, `Incoming_SMS_Alert_Audio_Id__c`, `Disable_Incoming_SMS_Sharing__c`, `Stop_Message_Url_Email_ALert__c` |

## Report types

76 report types come with the package. The useful ones:

| Report type | Base | Use |
| --- | --- | --- |
| SMS History (`CustomEntity$tdc_tsw__Message__c`) | SMS History | Most of our reports (Wunderbar `WA_*` pack) |
| SMS History with Lead / Contact / Account / Opportunity / Case / Campaign | SMS History + lookup | Report on parent-record fields. Rows without that lookup are dropped |
| SMS History with SMS History | SMS History + `Message__c` | Reply + the message it answered (reply time, which template got replies) |
| SMS History with SMS Template | | Results per template |
| Message Urls with SMS History | Message Url | Link clicks |
| SMS Unsubscribes (with Lead / Contact / …) | | Opt-out lists |
| Survey Responses (with Survey / Question / Lead / …) | | iText results |
| Drip Members (with Contact / Lead) | | Drip progress |
| Verify The Phone History | | Phone verification |
| Activities with SMS History, and other "Activities with …" | Tasks/Events | Activities linked to package records |
| "… History" (audit) | Field history | Changes to SMS History, Templates, Settings, Delivery Status, Message Url, Group Chat |

Report XML gotchas for custom report types (column tokens, buckets) are in `products/callanchor/kb/03-troubleshooting.md`.

## Query recipes

```sql
-- Messages for one record, newest first (any object)
SELECT Name, tdc_tsw__Channel__c, tdc_tsw__Status__c, tdc_tsw__Error_Code__c, tdc_tsw__Message_Text_New__c, CreatedDate
FROM tdc_tsw__Message__c WHERE tdc_tsw__Related_Object_Id__c = '<RecordId>' ORDER BY CreatedDate DESC

-- Failures in the last 7 days by error code (status alone misses some)
SELECT tdc_tsw__Error_Code__c, COUNT(Id) FROM tdc_tsw__Message__c
WHERE Name = 'Outgoing' AND tdc_tsw__Error_Code__c != null AND CreatedDate = LAST_N_DAYS:7 GROUP BY tdc_tsw__Error_Code__c

-- Replies and the message they answer
SELECT tdc_tsw__Message_Text_New__c, tdc_tsw__ContextId__c, tdc_tsw__Message__r.tdc_tsw__SMS_Template__r.Name
FROM tdc_tsw__Message__c WHERE Name = 'Incoming' AND CreatedDate = LAST_N_DAYS:30

-- Which user has which sender number
SELECT tdc_tsw__User_Name__c, tdc_tsw__Number__c, tdc_tsw__Default_Sender_Number__c, tdc_tsw__Org_SMS_Config__r.tdc_tsw__Provider__c
FROM tdc_tsw__SMS_APP_Number__c WHERE RecordType.DeveloperName = 'UserConfig'

-- Scheduled sends that never went out
SELECT Id, tdc_tsw__Source__c, tdc_tsw__Next_SMS_Send_Date__c FROM tdc_tsw__Scheduled_Sms__c
WHERE tdc_tsw__Status__c = null AND tdc_tsw__Next_SMS_Send_Date__c < TODAY

-- Package errors today
SELECT tdc_tsw__ClassName__c, tdc_tsw__MethodName__c, tdc_tsw__Exception_Message__c, CreatedDate
FROM tdc_tsw__SMS_Logs__c WHERE CreatedDate = TODAY ORDER BY CreatedDate DESC

-- Active drip campaigns that fire on record changes (check before bulk updates in prod)
SELECT Name, tdc_tsw__Related_Object_Name__c, tdc_tsw__Event__c, tdc_tsw__Criteria__c
FROM tdc_tsw__Drip_Campaign__c WHERE tdc_tsw__Status__c = 'Active' AND tdc_tsw__Event__c != 'None'
```
