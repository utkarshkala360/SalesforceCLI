# 04 · Package overview: modules, components, automation

What is inside the 360 SMS package, read from an installed org. The objects and fields are in [`05-data-model.md`](05-data-model.md) (meaning) and [`06-field-reference.md`](06-field-reference.md) (complete list).

**Source:** read-only describes and Tooling queries on Utkarsh - Dev (`--dev-utkarsh--`), 2026-12-30, plus record counts in Wunderbar prod. The package is managed, so Apex bodies are hidden. Where this file says what a component *does*, that comes from its name, its fields and the data we've seen, not from the code. Those statements are marked *(inferred)*.

## Two packages

| Package | Namespace | Version (dev, 2026-12-30) | Version (Wunderbar prod) | Licence in dev | What it adds |
| --- | --- | --- | --- | --- | --- |
| **360 SMS** | `tdc_tsw` | 1.323.12.1 | 1.323.23.2 | Active, per-user seats (`AllowedLicenses = -1` in dev means site-wide; customer prods have a seat count) | Everything: messaging, templates, history, drips, surveys, opt-out, settings |
| **SMS Add-On I** | `x360I` | 1.23.0.6 | 1.26.0.8 | Free | Meta (WhatsApp) template management, WhatsApp Personal sync ("WhatSync"), Route Mobile templates. Adds 4 fields to `tdc_tsw__Message_Template__c`, 1 object, 1 setting, 1 permission set |

Customer orgs run different versions. Check with `sf package installed list -o <alias>` before you rely on a field or behaviour that may be new.

**A user without a `tdc_tsw` seat can't see any package object**, not even through the API. A query from such a user fails with `sObject type 'tdc_tsw__Message__c' is not supported`. On 2026-12-30 this happened for our login in Century Real Estate prod. See [`01-access-debug.md`](01-access-debug.md).

## Modules

The package has no formal module list. This grouping comes from the objects, tabs and classes.

| # | Module | Objects | UI (tabs / components) | Notes |
| --- | --- | --- | --- | --- |
| 1 | **Messaging core** | SMS History `Message__c`, Scheduled SMS `Scheduled_Sms__c`, SMS Template `Message_Template__c`, SMS Folder `Folder__c` | Conversation View (`ltngConViewSMS`, record-page component), Messaging Inbox, `sms_Composing`, `smsBox`, Send SMS quick actions, Incoming Alert (utility bar) | Every message in or out is one SMS History record |
| 2 | **Bulk send** | Scheduled SMS (bulk sends create them per recipient) | SMS From Reports (`smsFromReport`), Send Bulk SMS from list views (`sendSMSListView`, VF `SendBulkSMS*`), Campaign send (`SendCampaignSMS`), CSV import (`ImportCsv`, `ExcelUploadBulkMessage`) | `Source__c` on SMS History says which one was used (see 05) |
| 3 | **Channels and providers** | SMS APP Number `SMS_APP_Number__c` (sender numbers), SmsConfig `SmsConfig__c` (phone fields per object) | SMS Setup (`/lightning/n/tdc_tsw__SMS_Setup`), My SMS Setup | Channels: SMS, MMS, WhatsApp (Business API), WhatsApp: Personal, Facebook, Instagram, Viber, LINE, WeChat, KakaoTalk, LinkedIn, WebChat, Voicemail |
| 4 | **Delivery tracking and link tracking** | Delivery Status `Delivery_Status__c`, Message Url `Message_Url__c` | Link Tracking page | Delivery callbacks update SMS History; short links (`minis.ms`) are logged as Message Url with click counts |
| 5 | **Compliance and opt-out** | SMS Unsubscribe `SMS_Unsubscribes__c`, Spam & Block `Spam_Block__c`, `SMS_Opt_out__c` on Account/Contact/Lead/Opportunity/Case, Keywords in SMS Setting | SMS Unsubscribes tab | Opt-out by keyword (Subscribe/Unsubscribe), per sender number or org-wide; blacklisted numbers; "Dark Hour" quiet time on scheduled sends |
| 6 | **Settings** | SMS Setting `General_Setup__c` (7 record types), SMS Incoming Alert `SMSIncomingAlert__c` (custom setting, key/value), Unicode Characters (custom setting), 6 protected settings | SMS Settings tab, `SMSGeneralSettings`, `OrgConfigSetup`, `UserConfigSetup`, `field_Mapping_Setup` | Out-of-office, signatures, number formats, keywords, field mapping |
| 7 | **Drip campaigns** | Drip Campaign, Drip Campaign Action, Drip Member, Drip Execution | Drip Campaign tab (`dripCampaign`), Drip Executions tab, `aI_DripSuggestion` | Multi-step sequences over SMS/WhatsApp/Email/Voicemail/Task, triggered by record create/update or keywords. **Fires on standard-object updates** (see Automation) |
| 8 | **iText (keyword surveys and chatbots)** | Survey, Question, Answer, Answer Action, Survey Response; older SMS Survey + Survey Answer | iText tab (`itextCreateSurvey`, `itextViewSurvey`) | Question → answer → next question trees, started by keyword; answers can run actions |
| 9 | **Group chat** | Group Chat, Group Chat Participant | `groupChatCreation` | Multi-party SMS threads. `Participant_Member_Id__c` is a Twilio member id, so Twilio Conversations only *(inferred)* |
| 10 | **Web chat** | Chat Transcript `ChatTranscript__c` | `webchatSetup`, `Create_ChatTranscript_Cmp` | Web chat sessions with start/end time, linked to Lead/Contact/Case |
| 11 | **Voice drop (RVM)** | Voice Drop `VoiceTemplate__c` | Voice Drop tab, RVM Template, `voicedropcmp` | Ringless voicemail; audio stored as File/Document |
| 12 | **Phone verification** | Verify The Phone History `VTM_History__c`; fields on Lead and Contact | VF `VerifyThePhone*`, `vtp_history` | Checks a number is valid and gets its carrier/type; result shown as an icon (`Phone_Status__c`) |
| 13 | **AI (iAgent)** | iAgent (record types AgentForce, x360 AI), iAgent Engagement, Conversation AI Analysis, History Analyzed; SMS Setting record type Prompt Template | `iAgentComp`, `aiAnalysis` | Auto-reply or reply suggestions per sender number; AI summary of a conversation over a date range |
| 14 | **User limits and alerts** | Fields on User (limits, alert audio) | Incoming Alert, `limitInfoCustomType` | Message caps per user per day/month, per send source |
| 15 | **Logging** | SMS Log `SMS_Logs__c` | SMS Log tab | Package exceptions, with class, method and transaction id. Look here first when a send fails without an error on SMS History |
| A1 | **Meta templates** (Add-On I) | `x360I__Meta_Category__c`, `x360I__Meta_Status__c`, `x360I__Rejection_Reason__c`, `x360I__Template_Data__c` on SMS Template | `createTemplateMeta`, `editTemplateMeta`, `metaTemplateView`, `getTemplateStatus`, `createCarouselMeta`, `createFlowMeta` | Create WhatsApp templates at Meta from Salesforce and sync their approval status (`MetaTemplateStatusSync_Batch`) |
| A2 | **WhatSync / WhatsApp Personal** (Add-On I) | WA Login History `x360I__WA_Login_History__c`, setting `x360I__Whatsync_Config` | `webWhatsAppUtilityIcon`, `whatSyncAssignmentManager` (WhatsApp Assignment Manager) | Syncs a user's personal WhatsApp (phone or WhatsApp Web / Chrome extension) into SMS History, channel `WhatsApp: Personal`. Logs QR scans and logins |

## Apps, tabs and permission sets

**Apps:** `360 SMS` (Classic, `SMS360`) and `360 SMS` (Lightning, `SMS360_Lightning`, with utility bar `X360_SMS_Lightning_UtilityBar`). Connected apps: `Incoming SMS 360`, `360 SMS Connect`.

**Tabs (23):** SMS History, Scheduled SMS, SMS Template, SMS Folders, SMS Settings, SMS Log, SMS Unsubscribes, Drip Campaign, Drip Executions, Voice Drop, RVM Template, Voice Templates, Messaging Inbox, Incoming Alert, My SMS Setup, SMS Setup, SMS To User, SMS From Reports, iText, SMS App Help. Deprecated (still installed): iText (Deprecated), Incoming Alert (Deprecated), SMS From Reports (Deprecated).

**Permission sets:**

| Permission set | Package | Use |
| --- | --- | --- |
| `SMS_App_Permission_Set` | tdc_tsw | Internal users. Assign with the seat |
| `SMS_AddOnI_Permission_Set` | x360I | Internal users, for Add-On I features (Meta templates, WhatSync) |
| `SMS_App_Permission_Set_Community` | tdc_tsw | Experience Cloud users |
| `SMS_App_Permission_Set_Site` | tdc_tsw | Site guest user (inbound webhooks, link tracking) *(inferred)* |

Some orgs also have a customer-made `Whatsapp_Permission_Set`.

**Email templates:** `BulkSMSFailTemplate` (bulk send failed), `Incoming_Message_Alert`, `Chatter_Incoming_Template`, `message_url_Alert` (link clicked), `Uninstallation`.

**Quick actions:** `Send_SMS` on Account, Contact, Lead, Opportunity, Campaign (Visualforce); global `Send_Message`; on SMS History: `Reply`, `Resend`, `Read_All`.

**Record pages / layouts:** SMS History and Group Chat Lightning pages; layouts per record type (`Incoming`, `Message Layout` for Outgoing, `VoiceMail`; `Org Config`, `User Config` on SMS APP Number).

## Automation the package runs

This matters for the prod zero-side-effects rule: when you update Lead, Contact, Account, Opportunity, Case or User, **package triggers run too**.

### Triggers (22, all active)

| Trigger | Object | Events | What it's for *(inferred)* |
| --- | --- | --- | --- |
| `LeadTrigger` | Lead | after insert, before + after update | Drip campaigns (record events), opt-out sync, relating SMS to converted records |
| `ContactTrigger` | Contact | after insert, after update | Drip campaigns, opt-out |
| `AccountTrigger` | Account | after insert, after update | Drip campaigns, opt-out |
| `OpportunityTrigger` | Opportunity | after insert, after update | Drip campaigns, opt-out |
| `CaseTrigger` | Case | after insert, after update | Drip campaigns, opt-out |
| `userDeactivationTrigger` | User | before update | Releases sender numbers and seats when a user is deactivated |
| `IncomingSmsAlert` | SMS History | before + after insert, before + after update | Incoming alerts, owner assignment, keyword handling, opt-out |
| `MessengerUserId` | SMS History | after insert, after update | Facebook Messenger user id matching |
| `ScheduleSMSTrigger` | Scheduled SMS | before + after insert, before + after update | Sends the message (immediately or at the scheduled time). See [`03-scheduled-sms-send-timing.md`](03-scheduled-sms-send-timing.md) |
| `SmsAppNumberTrigger` | SMS APP Number | before insert/update/delete, after insert | Keeps user and org number config in sync |
| `DeliveryStatusTrigger` | Delivery Status | after insert | Applies a delivery callback to SMS History |
| `messageUrlTrigger` | Message Url | after insert, before + after update | Click tracking, click email alert |
| `SMSLogTrigger` | SMS Log | before + after insert, before + after update | Emails the error to admins / 360 (`isEmail__c`) |
| `UpdateAllChildExecutions` | Drip Member | after update | Stops pending executions when a member is deactivated |
| `UpdateNextDripActionId` | Drip Campaign Action | after insert, after update, after delete | Keeps the action order chain (`Next_Action__c`) |
| `SurveyTrigger`, `QuestionTrigger`, `AnswerTrigger`, `SurveyAnswerTrigger` | iText objects | various | Survey tree validation |
| `GroupChatTrigger`, `GroupChatParticipantTrigger` | Group chat objects | update / delete | Sync with the provider conversation |
| `iAgentTrigger` | iAgent | after insert | AI agent setup |

**Drip campaigns are the real risk.** A Drip Campaign with `Event__c = isUpdated` or `isCreatedOrIsUpdate` on Lead, Contact, Opportunity, etc. sends messages when a record is updated and meets its criteria. Before a bulk update in prod, query `SELECT Name, tdc_tsw__Related_Object_Name__c, tdc_tsw__Event__c, tdc_tsw__Criteria__c FROM tdc_tsw__Drip_Campaign__c WHERE tdc_tsw__Status__c = 'Active'` and report what you find. (Wunderbar prod had 0 drip campaigns on 2026-12-30.)

### Flow

`Schedule in Real time 1.2` (`Schedule_in_Real_time`), Process Builder, active version 17. Package-owned. Don't edit or deactivate it.

### Scheduled jobs

| Job | Owner | Schedule (dev) |
| --- | --- | --- |
| `Update Delivery Status` | tdc_tsw (`UpdateDeliveryStatusScheduler`) | daily 00:00 |
| `UpdatecallLog`, `FetchRecFromProvider`, `DeleteRecFromProvider` | 360 CTI (`tdc_360CTI`), not SMS App | hourly / daily |

Other package batch classes run on demand: `genericApexBatch`, `BulkMessageBatch`, `ScheduleSMSBatch`, `SendDripExecutionsBatch`, `SurveyActionBatch`, `MetaTemplateStatusSync_Batch` (x360I), `RelateSMSToConvertedRecords_Batch`, `HistoryDeliveredSchedule`, `TrackSMSBatchSchedule`.

## Sending from automation (invocable actions)

Four Apex actions can be called from Flow:

| Action | Label | Inputs |
| --- | --- | --- |
| `tdc_tsw__GlobalSMSAndVoiceSender` | Send Message/VoiceDrop By Apex | **required:** `recordId`, `phoneApi` (phone field API name, or a number), `templateId` (template Id **or** message text), `messageType` (channel: `SMS`, `WhatsApp`, …). Optional: `senderNumber`, `ownerId`, `docId` (Document/Attachment for MMS), `relatedObjId` (when sending from an Event) |
| `tdc_tsw__GlobalSMSSender` | Send SMS From Process Builder | one string `param` (legacy, Process Builder format) |
| `tdc_tsw__GlobalVoiceDropSender` | Send VoiceDrop From Process Builder | one string `param` (legacy) |
| `tdc_tsw__GlobalPhoneVerifierPB` | Verify Phone From Process Builder | `recordId`, `phoneApi` |

The other way, which our flows use, is to **insert a `tdc_tsw__Scheduled_Sms__c` record**. SMS History rows created this way have `Source__c = 'GlobalSMSSender'`. Whether the date fields are filled decides whether the record is kept: see [`03-scheduled-sms-send-timing.md`](03-scheduled-sms-send-timing.md). Every send is a real message to a customer: treat it as a prod side effect.

## External endpoints (Remote Site Settings)

| Name | URL | Used for *(inferred)* |
| --- | --- | --- |
| `SMSApp_Provider` | `https://auth.360degreeapps.com` | 360 auth / token |
| `SMSApp_RS` | `https://360degreeapps.com` | 360 backend |
| `MediaAppProvider` | `https://api.360degreeapps.com` | Media upload (MMS, WhatsApp media) |
| `AppProvider` | `https://360dc.secure.force.com` | 360's own org (licensing, config sync) |
| `SMS_Provider` | `https://api.twilio.com` | Twilio |
| `meta_Remote_site` | `https://graph.facebook.com` | Meta Graph API (templates) |
| `meta_flowJSON_RS` | `https://mmg.whatsapp.net` | WhatsApp media / Flow JSON |
| `linkShortening` | `https://minis.ms` | Short links for link tracking |
| `Standard_RS`, `SalesforceSandbox_RS` | login / test.salesforce.com | OAuth |

## Providers in the code

Class names show these provider integrations: Twilio (`Twilio*`), Vonage/Nexmo (`Nexmo*`), Plivo, ValueFirst (`SendSMSValueFirst`), SMS India (`SMSIndiaIncoming`, `SMSINRestApi`), Route Mobile (`RouteMobileTemplateController`, x360I), Australia (`Aus*`), New Zealand (`NZ*`), and others with short prefixes (`AFT`, `Al`, `Snch`, `SNV`, `CB`/`SLB` voice). `NodeJSHelper` / `NodeJSDeliveryRest` point to 360's own relay. Salesforce Digital Engagement is supported too (`DE_Enable__c`).

Sender numbers store a provider code in `SMS_APP_Number__c.Provider__c`. Seen in our orgs: `360_RMGL26`, `360_RMGL26.1`, `360_RMGL26.2`, `360_UP32`. 360 support knows what each code means; it isn't in the org.

## Static resources

`Lightning_Resource` (icons, used in formulas), `resource_sms_file` (images such as the valid/invalid phone icons), `SMSApp_EmojiOne`, `SMS_APP_Resource`, `SMS_audio` (alert sound), `resource_Whatsync`, `lsk`.

## Component counts (dev, 1.323.12)

| Type | Count |
| --- | --- |
| Custom objects (incl. 2 list custom settings) | 33 tdc_tsw + 1 x360I |
| Protected settings (not queryable) | 6 |
| Custom fields (all objects incl. standard) | 640 |
| Apex classes | 435 (20 in x360I) |
| Apex triggers | 22 |
| Visualforce pages | 61 |
| LWC | 48 |
| Aura | 21 |
| Report types | 76 (see 05) |
| Remote site settings | 10 |
