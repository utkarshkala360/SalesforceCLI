/**
 * Go Au Pair - 360 InstantDocs (x360dc) document generation, running in parallel with the Conga buttons.
 *
 * Documents (key -> what the 360 button builds):
 *   CCSA  on HFApp__c : "GAP 360 - CCSA Package" = cover sheet page + CCSA (appended PDF) + Host Family Profile
 *                       (appended PDF), the same order as Conga's "CCSA to EchoSign" output. No Adobe Sign send and
 *                       no Account date stamp (demo scope, 2 Dec 2026). Adobe Sign text tags are printed unchanged.
 *
 * Every data set the Conga button took from a report is produced by running that same report
 * (GAP_CongaReportRows), so filters, sorting and formatting stay as the customer maintains them.
 * Templates are found by Name, so no record Ids are hard-coded.
 */
public with sharing class GAP_InstantDocsService {

    public class GapDocsException extends Exception {}

    public static final String TPL_CCSA_PART = 'GAP 360 - CCSA';
    public static final String TPL_HFP_PART  = 'GAP 360 - Host Family Profile';
    public static final String TPL_CCSA_PKG  = 'GAP 360 - CCSA Package';
    public static final String COVER_TITLE   = 'CCSA Cover Sheet (360 InstantDocs)';
    private static final String CREATED_FROM = 'Detail Page Button';
    private static final String X = 'X360ID.';

    /** Same text as the Conga button's DCL message. */
    public static final String CCSA_BLOCKED = 'Opportunity Stage must be at Pending Match Preliminary Placement OR '
        + 'Placement to send through echosign AND HF Favorite field populated on HF App AND All Critical Field '
        + 'Audits need to be reviewed';

    /** Adobe Sign text tags used in the templates; printed as plain text (the template engine rejects them raw). */
    public static final List<String> ADOBE_TAGS = new List<String>{
        '{{HP1SigA_es_:signer2:signature}}', '{{_es_:signer2:fullname}}', '{{Dte1_es_:signer2:date}}',
        '{{AP1SigA_es_:signer1:signature}}', '{{_es_:signer1:fullname}}', '{{Dte1_es_:signer1:date}}',
        '{{*Int_es_:signer1:initials}}', '{{*Int_es_:signer2:initials}}',
        '{{!VersionNumber_es_:signer1:default("CCSA_v15.8_250820_awk_clean.docx ")}}'
    };

    // ---------------------------------------------------------------- data sets

    /** Wrapper for the CCSA part (template "GAP 360 - CCSA"). */
    public static Map<String, Object> ccsaWrapper(Id hfappId) {
        HFApp__c app = hfapp(hfappId);
        String acct = app.Account__c;
        Map<String, Object> w = commonWrapper();
        putList(w, 'Infants',     GAP_CongaReportRows.rows('Infants', acct), true);
        putList(w, 'EduCare',     GAP_CongaReportRows.rows('EduCare_Children', acct), true);
        putList(w, 'SpecialCare', GAP_CongaReportRows.rows('Special_Care', acct), true);
        putList(w, 'Children',    GAP_CongaReportRows.rows('Conga_Children_Report', acct), false);
        putScalarsFromFirstRow(w, 'AccountInfo', GAP_CongaReportRows.rows('Account_Info', acct));
        return w;
    }

    private static Map<String, Object> commonWrapper() {
        Map<String, Object> w = new Map<String, Object>();
        for (String t : ADOBE_TAGS) {
            w.put(X + 'es_' + GAP_CongaReportRows.key(t.removeStart('{{').removeEnd('}}')).left(60), t);
        }
        w.put(X + 'today', Datetime.now().format('M/d/yy'));                 // CCSA footer DATE \@ "M/d/yy"
        w.put(X + 'nowStamp', Datetime.now().format('M/d/yyyy h:mm a'));    // Profile footer DATE \@ "M/d/yyyy h:mm am/pm"
        w.put(X + 'todayLong', Datetime.now().format('MMMM d, yyyy'));      // Conga TODAY / DATE \@ "MMMM d, yyyy"
        w.put(X + 'monthYear', Datetime.now().format('MMM-yy'));            // DATE \@ "MMM-yy" (Transition footer)
        return w;
    }

    private static void putList(Map<String, Object> w, String alias, List<Map<String, String>> rows, Boolean hideFlag) {
        w.put(X + alias, rows);
        if (hideFlag) {
            w.put(X + alias + 'Has', !rows.isEmpty());
        }
    }

    private static void putScalarsFromFirstRow(Map<String, Object> w, String alias, List<Map<String, String>> rows) {
        if (rows.isEmpty()) {
            return;
        }
        for (String k : rows[0].keySet()) {
            w.put(X + alias + '_' + k, rows[0].get(k));
        }
    }

    private static HFApp__c hfapp(Id hfappId) {
        List<HFApp__c> apps = [SELECT Id, Name, Account__c, Conga_CCSA_Button_Val__c FROM HFApp__c
                               WHERE Id = :hfappId WITH USER_MODE];
        if (apps.isEmpty()) {
            throw new GapDocsException('HF App not found.');
        }
        return apps[0];
    }

    // ---------------------------------------------------------------- generation

    public class Job {
        @AuraEnabled public String key;          // ccsa | hfp | package
        @AuraEnabled public String jobId;
        @AuraEnabled public String status;
        @AuraEnabled public String failReason;
        @AuraEnabled public String versionId;    // ContentVersion of the output
        @AuraEnabled public String documentId;   // ContentDocument of the output
    }

    // The CCSA button runs in three steps, each its own transaction (driven by the gapIdocsLauncher page):
    //   1 prepareCcsa      pre-check + list of photos (ContentVersion Ids, report order)
    //   2 makeThumbnails   per <= THUMB_CHUNK photos: Salesforce 720x480 preview -> temporary file on the HF App
    //   3 startCcsa        generate the CCSA part and the Host Family Profile part (photos = the thumbnails)
    //   4 finishCcsa       cover sheet page + both parts appended (when both parts are Completed)
    // Conga placed each photo from that same preview (renditionDownload THUMB720BY480). Originals of several MB break
    // the InstantDocs image renderer ("Maximum call stack size exceeded", tested 2 Dec 2026). Reading a preview counts
    // as a callout, so it cannot follow a save in the same transaction - hence the separate step per chunk.

    public static final Integer THUMB_CHUNK = 10;      // ~10 x 260 KB per transaction, well under the 6 MB heap
    private static final String THUMB_TITLE = 'GAP360 photo thumbnail (temporary)';

    @AuraEnabled
    public static List<String> prepareCcsa(Id hfappId) {
        HFApp__c app = hfapp(hfappId);
        if (app.Conga_CCSA_Button_Val__c != 4) {
            throw new AuraHandledException(CCSA_BLOCKED);
        }
        List<String> versions = new List<String>();
        if (templateId(TPL_HFP_PART, false) != null) {
            for (String rpt : new List<String>{ 'Conga_Account_File', 'Conga_Account_Files_2' }) {
                for (Map<String, String> r : GAP_CongaReportRows.rows(rpt, app.Account__c)) {
                    String v = versionIdOf(r.get('conga_file_url'));
                    if (v != null && !versions.contains(v)) {
                        versions.add(v);
                    }
                }
            }
        }
        return versions;
    }

    /** @return original ContentVersion Id (15) -> thumbnail ContentDocument Id. Files without a preview are left out. */
    @AuraEnabled
    public static Map<String, String> makeThumbnails(Id hfappId, List<String> versionIds) {
        if (versionIds.size() > THUMB_CHUNK) {
            throw new AuraHandledException('At most ' + THUMB_CHUNK + ' photos per call.');
        }
        return saveThumbnails(hfappId, versionIds, null);
    }

    /**
     * Page path: photo previews are made by background jobs (GAP_ThumbJob, THUMB_CHUNK per job), because a Lightning
     * page's session cannot read previews. Returns the run key the page passes to thumbnailStatus.
     */
    @AuraEnabled
    public static String startThumbnails(Id hfappId, List<String> versionIds) {
        String runKey = 'GAP360-' + String.valueOf(Datetime.now().getTime()) + '-' + String.valueOf(Crypto.getRandomInteger()).right(6);
        if (!versionIds.isEmpty()) {
            System.enqueueJob(new GAP_ThumbJob(hfappId, versionIds, 0, runKey));
        }
        return runKey;
    }

    public class ThumbStatus {
        @AuraEnabled public Map<String, String> thumbByVersion = new Map<String, String>();
        @AuraEnabled public Boolean done = false;
    }

    /** Thumbnails made so far for a run; done when all exist or no thumbnail job of this user is still running. */
    @AuraEnabled
    public static ThumbStatus thumbnailStatus(Id hfappId, String runKey, Integer total) {
        ThumbStatus st = new ThumbStatus();
        String prefix = runKey + ':';
        for (ContentVersion cv : [SELECT ContentDocumentId, Description FROM ContentVersion
                                  WHERE FirstPublishLocationId = :hfappId AND Title = :THUMB_TITLE
                                  AND Description LIKE :(prefix + '%') AND IsLatest = true WITH USER_MODE]) {
            st.thumbByVersion.put(cv.Description.removeStart(prefix), cv.ContentDocumentId);
        }
        Integer running = [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'GAP_ThumbJob'
                           AND CreatedById = :UserInfo.getUserId() AND CreatedDate = TODAY
                           AND Status IN ('Queued', 'Preparing', 'Processing', 'Holding')];
        st.done = st.thumbByVersion.size() >= total || running == 0;
        return st;
    }

    /** Reads previews (falls back to small originals) and saves them; Description = runKey:version when runKey set. */
    public static Map<String, String> saveThumbnails(Id hfappId, List<String> versionIds, String runKey) {
        List<ContentVersion> batch = new List<ContentVersion>();
        List<String> origins = new List<String>();
        List<String> needOriginal = new List<String>();
        String path = '/sfc/servlet.shepherd/version/renditionDownload?rendition=THUMB720BY480&versionId=';
        for (String v : versionIds) {                         // all reads (callouts) before the save
            String enc = EncodingUtil.urlEncode(v, 'UTF-8');
            // From a Lightning page a relative URL resolves on the lightning domain and returns a web page,
            // so try the org's own domain first; keep only real images (JPEG/PNG signature).
            Blob b = readImage(URL.getOrgDomainUrl().toExternalForm() + path + enc);
            if (b == null) {
                b = readImage(path + enc);
            }
            if (b == null) {
                needOriginal.add(v);
                continue;
            }
            batch.add(new ContentVersion(Title = THUMB_TITLE, PathOnClient = 'thumb.jpg', VersionData = b,
                                         FirstPublishLocationId = hfappId,
                                         Description = runKey == null ? null : runKey + ':' + v.left(15)));
            origins.add(v.left(15));
        }
        if (!needOriginal.isEmpty()) {
            // no preview available: use the original if it is small enough for the renderer
            for (ContentVersion o : [SELECT Id, VersionData, FileExtension FROM ContentVersion
                                     WHERE Id IN :needOriginal AND ContentSize <= :MAX_ORIGINAL_BYTES
                                     AND FileExtension IN ('jpg', 'jpeg', 'png') WITH USER_MODE]) {
                batch.add(new ContentVersion(Title = THUMB_TITLE, PathOnClient = 'thumb.' + o.FileExtension,
                                             VersionData = o.VersionData, FirstPublishLocationId = hfappId,
                                             Description = runKey == null ? null : runKey + ':' + String.valueOf(o.Id).left(15)));
                origins.add(String.valueOf(o.Id).left(15));
            }
        }
        Map<String, String> out = new Map<String, String>();
        if (batch.isEmpty()) {
            return out;
        }
        insert as user batch;
        Map<Id, String> originOf = new Map<Id, String>();
        for (Integer k = 0; k < batch.size(); k++) {
            originOf.put(batch[k].Id, origins[k]);
        }
        for (ContentVersion cv : [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id IN :originOf.keySet()
                                  WITH USER_MODE]) {
            out.put(originOf.get(cv.Id), cv.ContentDocumentId);
        }
        return out;
    }

    @AuraEnabled
    public static List<Job> startCcsa(Id hfappId, Map<String, String> thumbByVersion) {
        HFApp__c app = hfapp(hfappId);
        if (app.Conga_CCSA_Button_Val__c != 4) {
            throw new AuraHandledException(CCSA_BLOCKED);
        }
        // Both parts in ONE dispatch call: a second dispatch in the same transaction is dropped (tested 2 Dec 2026).
        Map<String, Map<String, Object>> parts = new Map<String, Map<String, Object>>{ TPL_CCSA_PART => ccsaWrapper(hfappId) };
        if (templateId(TPL_HFP_PART, false) != null) {
            parts.put(TPL_HFP_PART, hfpWrapper(hfappId, thumbByVersion == null ? new Map<String, String>() : thumbByVersion));
        }
        return dispatch(hfappId, parts);
    }

    /** Originals up to this size are used when Salesforce has no preview (9 MB broke the renderer; 1.7 MB worked). */
    private static final Integer MAX_ORIGINAL_BYTES = 2500000;

    /** Reads a URL of this org; returns the bytes only when they are a JPEG or PNG image, else null. */
    @TestVisible
    private static Blob readImage(String url) {
        try {
            Blob b = Test.isRunningTest() ? null : new PageReference(url).getContent();
            if (b == null || b.size() < 100) {
                return null;
            }
            String head = EncodingUtil.convertToHex(b).left(8).toLowerCase();
            return (head.startsWith('ffd8ff') || head == '89504e47') ? b : null;
        } catch (Exception e) {
            return null;
        }
    }

    private static String versionIdOf(String congaFileUrl) {
        return congaFileUrl != null && congaFileUrl.contains('versionId=')
            ? congaFileUrl.substringAfter('versionId=').left(18) : null;
    }

    /** Step 2: cover sheet page + the finished parts appended in Conga's order. */
    @AuraEnabled
    public static Job finishCcsa(Id hfappId, String ccsaDocumentId, String hfpDocumentId) {
        Map<String, Object> w = commonWrapper();
        w.put(X + 'coverSheet', coverSheetDocumentId());
        w.put(X + 'ccsaDoc', ccsaDocumentId);
        w.put(X + 'hfpDoc', hfpDocumentId == null ? '' : hfpDocumentId);
        w.put(X + 'hfpHas', hfpDocumentId != null);
        return dispatch(hfappId, new Map<String, Map<String, Object>>{ TPL_CCSA_PKG => w })[0];
    }

    public static final Integer FAMILY_PHOTO_SLOTS = 60;   // most in QA on 2 Dec 2026: 56
    public static final Integer OTHER_PHOTO_SLOTS  = 40;   // most in QA on 2 Dec 2026: 34
    private static final String BOX_ON  = '☒';
    private static final String BOX_OFF = '☐';

    /** Wrapper for the Host Family Profile part (template "GAP 360 - Host Family Profile"). */
    public static Map<String, Object> hfpWrapper(Id hfappId, Map<String, String> thumbByVersion) {
        HFApp__c app = hfapp(hfappId);
        String acct = app.Account__c;
        Map<String, Object> w = commonWrapper();
        putScalarsFromFirstRow(w, 'AccountInfo', GAP_CongaReportRows.rows('Account_Info', acct));
        List<Map<String, String>> parents = GAP_CongaReportRows.rows('Conga_Parents', acct);
        for (Map<String, String> p : parents) {          // Conga {{CHECKBOX:Primary_Contact_Day-to-Day}}
            String v = (p.get('primary_contact_day_to_day') == null ? '' : p.get('primary_contact_day_to_day')).toLowerCase();
            p.put('primary_contact_day_to_day_box', (v == 'true' || v == '1' || v == 'yes' || v == 'checked') ? BOX_ON : BOX_OFF);
        }
        putList(w, 'Parents', parents, false);
        putList(w, 'Children', GAP_CongaReportRows.rows('Conga_Children_Report', acct), false);
        putPhotoSlots(w, 'af', GAP_CongaReportRows.rows('Conga_Account_File', acct), FAMILY_PHOTO_SLOTS, true, thumbByVersion);
        putPhotoSlots(w, 'ao', GAP_CongaReportRows.rows('Conga_Account_Files_2', acct), OTHER_PHOTO_SLOTS, false, thumbByVersion);
        return w;
    }

    /**
     * One slot per photo, in report order: <p>NOn, <p>NCap, <p>NImg (ContentDocument Id for {#Pages()}),
     * <p>NCat and <p>NHead (true when the category differs from the previous photo = Conga TABLEGROUP heading).
     */
    private static void putPhotoSlots(Map<String, Object> w, String pre, List<Map<String, String>> rows, Integer slots,
                                      Boolean grouped, Map<String, String> thumbByVersion) {
        Integer n = 0;
        String lastCat;
        for (Map<String, String> r : rows) {
            String v = versionIdOf(r.get('conga_file_url'));
            String doc = v == null ? null : thumbByVersion.get(v.left(15));
            if (doc == null) {
                continue;                       // Conga showed no picture for an unreadable file either
            }
            if (n == slots) {
                break;
            }
            n++;
            String k = X + pre + n;
            String cat = r.get('file_category_name');
            w.put(k + 'On', true);
            w.put(k + 'Cap', r.get('caption'));
            w.put(k + 'Img', doc);
            w.put(k + 'Cat', cat);
            w.put(k + 'Head', grouped && cat != lastCat);
            lastCat = cat;
        }
        for (Integer i = n + 1; i <= slots; i++) {
            w.put(X + pre + i + 'On', false);
            w.put(X + pre + i + 'Head', false);
            w.put(X + pre + i + 'Img', '');
        }
    }

    // ---------------------------------------------------------------- single-document buttons

    public static final String TPL_TRANSITION = 'GAP 360 - Transition Cover Sheet';     // Opportunity
    public static final String TPL_SUPPORT    = 'GAP 360 - Support Letter';             // Opportunity
    public static final String TPL_WS_LABELS  = 'GAP 360 - Workshop Labels';            // Go_Au_Pair_Success_Workshop__c
    public static final String TPL_WS_TAGS    = 'GAP 360 - Workshop Name Tags';
    public static final String TPL_WS_LETTERS = 'GAP 360 - Workshop Support Letters';

    private static final Map<String, String> TEMPLATE_OF_DOC = new Map<String, String>{
        'TRANSITION' => TPL_TRANSITION, 'SUPPORT' => TPL_SUPPORT,
        'WS_LABELS' => TPL_WS_LABELS, 'WS_NAMETAGS' => TPL_WS_TAGS, 'WS_LETTERS' => TPL_WS_LETTERS
    };

    /** Opportunity date fields the templates print; Conga printed them as M/d/yyyy h:mm:ss a (e.g. 2/20/2023 12:00:00 AM). */
    private static final List<String> OPP_DATE_FIELDS = new List<String>{ 'Date_2Week_BD_Period_Ends__c', 'Placed_AP_SEVIS_Start_Dt__c' };

    /** One-step documents (same reports and filter values as the Conga buttons). */
    @AuraEnabled
    public static List<Job> startDoc(Id recordId, String doc) {
        String tpl = TEMPLATE_OF_DOC.get(doc);
        if (tpl == null) {
            throw new AuraHandledException('Unknown document: ' + doc);
        }
        return dispatch(recordId, new Map<String, Map<String, Object>>{ tpl => docWrapper(recordId, doc) });
    }

    public static Map<String, Object> docWrapper(Id recordId, String doc) {
        Map<String, Object> w = commonWrapper();
        if (doc == 'TRANSITION' || doc == 'SUPPORT') {
            Opportunity o = Database.query('SELECT Id, AccountId, Placed_Au_Pair_ID__c, ' + String.join(OPP_DATE_FIELDS, ', ')
                                           + ' FROM Opportunity WHERE Id = :recordId WITH USER_MODE');
            for (String f : OPP_DATE_FIELDS) {
                w.put(X + 'd_' + GAP_CongaReportRows.key(f), congaDate(o.get(f)));
            }
            if (doc == 'TRANSITION') {
                // Conga: [APTran] without pv0 = this Opportunity; [APTranEarlyT] pv0 = Placed_Au_Pair_ID__c; [Children] pv0 = AccountId
                putList(w, 'APTran', GAP_CongaReportRows.rows('APTran', o.Id), false);
                putList(w, 'APTranEarlyT', GAP_CongaReportRows.rows('APTranEarlyT', String.valueOf(o.get('Placed_Au_Pair_ID__c'))), false);
                putList(w, 'Children', GAP_CongaReportRows.rows('Conga_Children_Report', o.AccountId), false);
            }
        } else if (doc == 'WS_LABELS') {
            putList(w, 'Contact', GAP_CongaReportRows.rows('Conga_apContact_Report', id15(recordId)), false);
        } else if (doc == 'WS_NAMETAGS') {
            putList(w, 'Opportunity', GAP_CongaReportRows.rows('Conga_Opportunity_Report', id15(recordId)), false);
        } else if (doc == 'WS_LETTERS') {
            putList(w, 'Workshop', GAP_CongaReportRows.rows('Conga_WorkshopMgmt_Report', id15(recordId)), false);
        }
        return w;
    }

    /**
     * The Conga links passed {!Go_Au_Pair_Success_Workshop__c.Id}, which is the 15-character Id, and
     * Opportunity.Go_Au_Pair_Success_Workshop_ID__c stores 15 characters - an 18-character filter value matches nothing.
     */
    private static String id15(Id recordId) {
        return String.valueOf(recordId).left(15);
    }

    private static String congaDate(Object v) {
        if (v == null) {
            return '';
        }
        if (v instanceof Date) {
            Date d = (Date) v;
            return d.month() + '/' + d.day() + '/' + d.year() + ' 12:00:00 AM';
        }
        return ((Datetime) v).format('M/d/yyyy h:mm:ss a');
    }

    private static final Map<String, String> KEY_OF_TEMPLATE = new Map<String, String>{
        TPL_CCSA_PART => 'ccsa', TPL_HFP_PART => 'hfp', TPL_CCSA_PKG => 'package',
        TPL_TRANSITION => 'doc', TPL_SUPPORT => 'doc', TPL_WS_LABELS => 'doc', TPL_WS_TAGS => 'doc', TPL_WS_LETTERS => 'doc'
    };

    /**
     * Status of every document of the given dispatch jobs (the page polls this). One entry per expected document:
     * 'Queued' until the package has created its record.
     */
    @AuraEnabled
    public static List<Job> status(List<String> jobIds, List<String> expectedKeys) {
        List<String> likes = new List<String>();
        for (String j : jobIds) {
            likes.add(j.left(15) + '%');
        }
        Map<String, Job> byKey = new Map<String, Job>();
        for (String k : expectedKeys) {
            Job s = new Job();
            s.key = k;
            s.status = 'Queued';
            byKey.put(k, s);
        }
        Map<String, String> keyOfVersion = new Map<String, String>();
        for (x360dc__X360_Document_Manager__c m : [
                SELECT x360dc__Batch_Job_Id__c, x360dc__Status__c, x360dc__Fail_Reason__c, x360dc__Document_Version_Id__c,
                       x360dc__Template__r.Name
                FROM x360dc__X360_Document_Manager__c WHERE x360dc__Batch_Job_Id__c LIKE :likes WITH USER_MODE]) {
            String k = KEY_OF_TEMPLATE.get(m.x360dc__Template__r.Name);
            Job s = byKey.get(k);
            if (s == null) {
                continue;
            }
            s.jobId = m.x360dc__Batch_Job_Id__c;
            s.status = m.x360dc__Status__c;
            s.failReason = m.x360dc__Fail_Reason__c;
            s.versionId = m.x360dc__Document_Version_Id__c;
            if (s.versionId != null) {
                keyOfVersion.put(s.versionId, k);
            }
        }
        if (!keyOfVersion.isEmpty()) {
            for (ContentVersion cv : [SELECT Id, ContentDocumentId FROM ContentVersion
                                      WHERE Id IN :keyOfVersion.keySet() WITH USER_MODE]) {
                byKey.get(keyOfVersion.get(String.valueOf(cv.Id).left(18))).documentId = cv.ContentDocumentId;
            }
        }
        return byKey.values();
    }

    /**
     * Removes the intermediate files of a CCSA run once the package exists (Conga produced one file only): the two
     * part PDFs, the photo previews, and the InstantDocs Manager records of the two parts, so the manager shows one
     * document per click. Only part records are touched - never a package or any other template's record.
     */
    @AuraEnabled
    public static void removeParts(List<String> documentIds) {
        Set<String> versions = new Set<String>();
        for (ContentVersion cv : [SELECT Id FROM ContentVersion WHERE ContentDocumentId IN :documentIds WITH USER_MODE]) {
            versions.add(String.valueOf(cv.Id).left(15));
        }
        List<ContentDocument> docs = [SELECT Id FROM ContentDocument WHERE Id IN :documentIds WITH USER_MODE];
        delete as user docs;
        Config.deletePartRecords(versions);
    }

    /** One dispatch call for all documents (template name -> wrapper); returns one Job per document, same jobId. */
    private static List<Job> dispatch(Id recordId, Map<String, Map<String, Object>> docs) {
        List<Map<String, Object>> maps = new List<Map<String, Object>>();
        for (String templateName : docs.keySet()) {
            maps.add(new Map<String, Object>{
                'x360dc__Template__c'           => String.valueOf(templateId(templateName, true)),
                'x360dc__Parent_Record_Id__c'   => String.valueOf(recordId),
                'x360dc__Parent_Object_Name__c' => recordId.getSObjectType().getDescribe().getName(),
                'x360dc__Created_From__c'       => CREATED_FROM,
                'x360dc__Status__c'             => 'Draft',
                'x360dc__Document_Type__c'      => 'PDF',
                'listOfWrapper'                 => JSON.serialize(docs.get(templateName))
            });
        }
        String jobId = x360dc.DocumentGeneration.dispatch(maps);
        List<Job> out = new List<Job>();
        for (String templateName : docs.keySet()) {
            Job j = new Job();
            j.key = KEY_OF_TEMPLATE.get(templateName);
            j.jobId = jobId;
            j.status = 'Queued';
            out.add(j);
        }
        return out;
    }

    private static Id templateId(String name, Boolean required) {
        Id t = Config.templateId(name);
        if (t == null && required) {
            throw new GapDocsException('Active InstantDocs template not found: ' + name);
        }
        return t;
    }

    private static String coverSheetDocumentId() {
        String doc = Config.coverSheetDocumentId(templateId(TPL_CCSA_PKG, true));
        if (doc == null) {
            throw new GapDocsException('Cover sheet file not found on template "' + TPL_CCSA_PKG + '": ' + COVER_TITLE);
        }
        return doc;
    }

    /**
     * Templates and the cover sheet are fixed configuration, read in system mode so every user who may press the
     * button finds them. A user's file query only returns files they own or that are shared with them - an admin
     * without "Query All Files" got "Cover sheet file not found" (2 Dec 2026). The InstantDocs engine reads the file
     * itself as the authorised InstantDocs user, so the user's own file access does not matter.
     */
    private without sharing class Config {
        Id templateId(String name) {
            List<x360dc__Template__c> t = [SELECT Id FROM x360dc__Template__c
                                           WHERE Name = :name AND x360dc__IsActive__c = true WITH SYSTEM_MODE LIMIT 1];
            return t.isEmpty() ? null : t[0].Id;
        }

        /** Manager records of the CCSA / Profile parts whose output version is one of the given (15-char) Ids. */
        void deletePartRecords(Set<String> versionIds15) {
            if (versionIds15.isEmpty()) {
                return;
            }
            List<x360dc__X360_Document_Manager__c> gone = new List<x360dc__X360_Document_Manager__c>();
            for (x360dc__X360_Document_Manager__c m : [
                    SELECT Id, x360dc__Document_Version_Id__c FROM x360dc__X360_Document_Manager__c
                    WHERE x360dc__Template__r.Name IN (:TPL_CCSA_PART, :TPL_HFP_PART) AND x360dc__Document_Version_Id__c != null
                    AND CreatedDate = LAST_N_DAYS:2 WITH SYSTEM_MODE]) {
                if (versionIds15.contains(m.x360dc__Document_Version_Id__c.left(15))) {
                    gone.add(m);
                }
            }
            delete gone;
        }

        String coverSheetDocumentId(Id packageTemplateId) {
            List<ContentDocumentLink> l = [SELECT ContentDocumentId FROM ContentDocumentLink
                                           WHERE LinkedEntityId = :packageTemplateId
                                           AND ContentDocument.Title = :COVER_TITLE WITH SYSTEM_MODE
                                           ORDER BY ContentDocument.CreatedDate DESC LIMIT 1];
            return l.isEmpty() ? null : l[0].ContentDocumentId;
        }
    }
    private static final Config Config = new Config();
}