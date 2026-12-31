public with sharing class InstantDocsCustomDocController {


    private static final String  CREATED_FROM        = 'Detail Page Button';
    private static final String  OWNED_PROPERTY_TYPE = 'Owned';
    private static final Integer LOOKBACK_SECONDS    = 15;


    // ── Template -> wrapper routing ──
    private static final String WRAPPER_ADDRESS         = 'ADDRESS';
    private static final String WRAPPER_CREDIT_FACILITY = 'CREDIT_FACILITY';


    /** Template object (x360dc__SObject_Name__c, lowercase) -> wrapper type. Others get DEFAULT_WRAPPER. */
    private static final Map<String, String> TEMPLATE_OBJECT_WRAPPER_MAP = new Map<String, String>{   // NEW
        'credit_facility__c' => WRAPPER_CREDIT_FACILITY                                         // NEW
    };
    private static final String DEFAULT_WRAPPER = WRAPPER_ADDRESS;   
    private static final Map<String, String> BANKING_SUMMARY_FIELDS = new Map<String, String>{
        'Bank_Name__c' => 'Bank_Name__c',
        'BankACNo__c'  => 'BankACNo__c'
    };
     private static final Map<String, String> CREDIT_CONDITION_FIELDS = new Map<String, String>{
        'Name'    => 'Name',             // Credit Conditions No. (CC-xxxxxx)
        'Name__c' => 'Name__c'           // condition text (field label "Name")
    };
    private static final Map<String, String> GUARANTOR_FIELDS = new Map<String, String>{
        'Name'         => 'Name',              // record ID (e.g. 285404)
        'customerName' => 'Customer__r.Name'   // guarantor / co-applicant person name
    };


	


    // ── Loan Kit wrapper: "Loan Agreement…" templates on Credit_Facility__c ──
    private static final String WRAPPER_LOAN_KIT = 'LOAN_KIT';
    /** Templates whose Name starts with this (case-insensitive) use the Loan Kit wrapper, whatever their object. */
    private static final String LOAN_KIT_TEMPLATE_NAME_PREFIX = 'loan agreement';
    private static final String CREDIT_DIS_MEMO = 'credit disbursal memo';
    /** LAP Application Form templates (Entity and Individual, on Opportunity): names containing both 'app form' and 'lap'. */
    private static final String WRAPPER_LAP_APP_FORM = 'LAP_APP_FORM';
    /** LAP Credit Facility Agreement (Credit_Facility__c): names containing both 'lap' and 'facility agreement'. */
    private static final String WRAPPER_LAP_FACILITY_AGREEMENT = 'LAP_FACILITY_AGREEMENT';
    private static final String KFS_TEMP = 'kfs';
    /** HDFC Life MEF for LAP (Insurance__c), e.g. 'LAP_HDFCLife Insurance'. */
    private static final String WRAPPER_HDFC_LIFE_LAP = 'HDFC_LIFE_LAP';
    /** ICICI Lombard Home Protect for LAP (Insurance__c), e.g. 'LAP_IciciLombard Insurance'. */
    private static final String WRAPPER_ICICI_LOMBARD_LAP = 'ICICI_LOMBARD_LAP';
    /** ICICI Pru Super Protect Credit for LAP (Insurance__c), e.g. 'LAP_ICICIPru Insurance'. */
    private static final String WRAPPER_ICICI_PRU_LAP = 'ICICI_PRU_LAP';
    /** Kotak Life membership form for LAP (Insurance__c), e.g. 'LAP_KotakLifeInsurance'. */
    private static final String WRAPPER_KOTAK_LIFE_LAP = 'KOTAK_LIFE_LAP';

    /**
     * LAP insurance templates (x360dc__SObject_Name__c = Insurance__c) are routed by name, in two steps:
     *  1. the name must contain 'lap' as a separate word ('LAP_HDFCLife Insurance', 'HDFC Life Doc LAP');
     *     the UBL templates ('HDFC Life Insurance Doc UBL', 'ICICI Pru Life Insurance UBL') do not.
     *  2. the insurer key below must appear in the name once it is lower-cased and every space, '_', '-' and '.'
     *     is removed: 'LAP_HDFCLife Insurance' -> 'laphdfclifeinsurance' contains 'hdfclife'.
     * To change a check, or add an insurer, edit this map only (key = insurer text in the name, value = wrapper).
     * Keys must not overlap with each other.
     */
    private static final Map<String, String> LAP_INSURANCE_TEMPLATE_KEYS = new Map<String, String>{
        'hdfclife'     => WRAPPER_HDFC_LIFE_LAP,
        'icicilombard' => WRAPPER_ICICI_LOMBARD_LAP,
        'icicipru'     => WRAPPER_ICICI_PRU_LAP,
        'kotaklife'    => WRAPPER_KOTAK_LIFE_LAP
    };
    private static final Pattern LAP_WORD = Pattern.compile('(^|[^a-z0-9])lap([^a-z0-9]|$)');
     
    /** Wrapper row key -> field path. The key is the tag used inside the X360ID loop in Word. */
    private static final Map<String, String> LOAN_KIT_SIGNATORY_FIELDS = new Map<String, String>{
        'Name'                                   => 'Name',
        'Designation_of_Authorized_Signatory__c' => 'Designation_of_Authorized_Signatory__c',
        'IsActive'                               => 'Is_Active__c',
        'PrimaryApplicantId'                     => 'Parent_Primary_Applicant__c'
    };
    private static final Map<String, String> LOAN_KIT_GUARANTOR_FIELDS = new Map<String, String>{
        'Organization_constitution__c' => 'Customer__r.Organization_constitution__c'
    };

    private static final Map<String, String> LOAN_KIT_COAPP_FIELDS = new Map<String, String>{
        'Type'            => 'Type__c',
        'RecordTypeName'  => 'RecordType.Name',
        'CustomerName'    => 'Customer__r.Name',
        'Constitution'    => 'Customer__r.Organization_constitution__c',
        'AuthName'        => 'Related_Auth_Name__c',
        'AuthDesignation' => 'Related_Auth_Designation__c',
        'PAN'             => 'Customer__r.PAN__c',
        'Address'         => 'Customer__r.Preferred_Communication__c'
    };
    private static final Map<String, String> LOAN_KIT_BANKING_FIELDS = new Map<String, String>{
        'BankACNo__c'            => 'BankACNo__c',
        'BankName__c'            => 'BankName__c',
        'Bank_Name__c'           => 'Bank_Name__c',
        'Account_Holder_Name__c' => 'Account_Holder_Name__c'
    };




   /** Fields never sent in a wrapper row (lowercase API names): integration payloads. */
    private static final Set<String> EXCLUDED_FIELDS = new Set<String>{                       // NEW
        'address_match_api_request__c',                                               // NEW
        'address_match_api_response__c'                                                // NEW
    };


    public class TemplateOption {
        @AuraEnabled public String value;
        @AuraEnabled public String label;
        @AuraEnabled public String documentType;
    }


    /** Returned by generateDocument; the LWC passes both values back on every poll. */
    public class GenerationStart {
        @AuraEnabled public String jobId;
        @AuraEnabled public Long   startedAtMillis;
    }


    public class GenerationStatus {
        @AuraEnabled public String  jobStatus;
        @AuraEnabled public String  jobError;
        @AuraEnabled public String  docManagerId;
        @AuraEnabled public String  docManagerName;
        @AuraEnabled public String  docStatus;
        @AuraEnabled public String  failReason;
        @AuraEnabled public String  contentDocumentId;
        @AuraEnabled public Boolean isDone    = false;
        @AuraEnabled public Boolean isSuccess = false;
    }


    /**
     * @description Active 360 InstantDocs templates mapped to the given object.
     */
    @AuraEnabled(cacheable=true)
    public static List<TemplateOption> getTemplates(String objectApiName, Id recordId) {
        List<TemplateOption> options = new List<TemplateOption>();
        if (recordId != null) {
            objectApiName = recordId.getSObjectType().getDescribe().getName();
        }
        if (String.isBlank(objectApiName)) { return options; }


        for (x360dc__Template__c t : [
            SELECT Id, Name, x360dc__Document_Type__c
            FROM   x360dc__Template__c
            WHERE  x360dc__SObject_Name__c = :objectApiName
              AND  x360dc__IsActive__c = true
            WITH USER_MODE
            ORDER BY Name
        ]) {
            TemplateOption o = new TemplateOption();
            o.value        = t.Id;
            o.label        = t.Name;
            o.documentType = t.x360dc__Document_Type__c;
            options.add(o);
        }
        return options;
    }


    /**
     * @description Builds the wrapper for the selected template and starts generation
     *              through the package's global dispatch.
     */
    @AuraEnabled
    public static GenerationStart generateDocument(Id recordId, Id templateId, String documentType) {
        if (recordId == null || templateId == null || String.isBlank(documentType)) {
            throw new AuraHandledException('Record, template and document type are required.');
        }
        try {
            GenerationStart result = new GenerationStart();
            result.startedAtMillis = Datetime.now().getTime();


            Map<String, Object> fieldMap = new Map<String, Object>{
                'x360dc__Template__c'           => String.valueOf(templateId),
                'x360dc__Parent_Record_Id__c'   => String.valueOf(recordId),
                'x360dc__Parent_Object_Name__c' => recordId.getSObjectType().getDescribe().getName(),
                'x360dc__Document_Type__c'      => documentType,
                'x360dc__Created_From__c'       => CREATED_FROM,
                'x360dc__Status__c'             => 'Draft',
                'listOfWrapper'                 => buildWrapperJsonForTemplate(recordId, templateId)
            };


            result.jobId = x360dc.DocumentGeneration.dispatch(new List<Map<String, Object>>{ fieldMap });
            return result;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }


    /**
     * @description Address wrapper JSON for an Opportunity. Exposed so the data can be checked
     *              (anonymous Apex or a future preview) without generating a document.
     */
    @AuraEnabled(cacheable=true)
    public static String getWrapperJson(Id recordId) {
        try {
            return buildWrapperJson(recordId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }


    /**
     * @description Wrapper JSON exactly as generateDocument would send it for this record and
     *              template (routing included). For checking data without generating a document.
     */
    @AuraEnabled(cacheable=true)
    public static String getWrapperJsonForTemplate(Id recordId, Id templateId) {
        try {
            return buildWrapperJsonForTemplate(recordId, templateId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }


    /**
     * @description Polled by the LWC. The Document Manager record is the source of truth:
     *              once found, its Status__c decides the outcome. The batch job is only
     *              consulted to stop polling early when the batch itself failed before
     *              creating any record. "Batch finished, record not visible yet" simply
     *              keeps polling.
     */
    @AuraEnabled
    public static GenerationStatus getGenerationStatus(String jobId, Id recordId, Id templateId, Long startedAtMillis) {
        GenerationStatus s = new GenerationStatus();


        x360dc__X360_Document_Manager__c dm = findDocumentManager(jobId, recordId, templateId, startedAtMillis);
        if (dm != null) {
            s.docManagerId   = dm.Id;
            s.docManagerName = dm.Name;
            s.docStatus      = dm.x360dc__Status__c;
            s.failReason     = dm.x360dc__Fail_Reason__c;
            if (s.docStatus == 'Completed') {
                s.isDone            = true;
                s.isSuccess         = true;
                s.contentDocumentId = resolveContentDocumentId(dm.x360dc__Document_Version_Id__c);
            } else if (s.docStatus == 'Failed') {
                s.isDone = true;
            }
            return s;
        }


        if (String.isNotBlank(jobId)) {
            for (AsyncApexJob j : [
                SELECT Status, ExtendedStatus, NumberOfErrors
                FROM   AsyncApexJob
                WHERE  Id = :jobId
                LIMIT 1
            ]) {
                s.jobStatus = j.Status;
                if (j.NumberOfErrors > 0 || j.Status == 'Failed' || j.Status == 'Aborted') {
                    s.jobError = String.isNotBlank(j.ExtendedStatus) ? j.ExtendedStatus : ('Batch job ' + j.Status + '.');
                    s.isDone   = true;
                }
            }
        }
        return s;
    }


    // ──────────────────────────────────────────────────────────────────────────
    // Document Manager lookup
    // ──────────────────────────────────────────────────────────────────────────


    /**
     * @description Finds the Document Manager for this generation. First by the batch job Id
     *              the package stamps on the record; if that is not visible yet, by parent
     *              record, template, current user and creation time since the button click.
     */
    private static x360dc__X360_Document_Manager__c findDocumentManager(
        String jobId, Id recordId, Id templateId, Long startedAtMillis
    ) {
        if (String.isNotBlank(jobId)) {
            String jobId15 = jobId.length() >= 15 ? jobId.left(15) : jobId;
            List<x360dc__X360_Document_Manager__c> byJob = [
                SELECT Id, Name, x360dc__Status__c, x360dc__Fail_Reason__c, x360dc__Document_Version_Id__c
                FROM   x360dc__X360_Document_Manager__c
                WHERE  x360dc__Batch_Job_Id__c = :jobId OR x360dc__Batch_Job_Id__c = :jobId15
                WITH USER_MODE
                ORDER BY CreatedDate DESC
                LIMIT 1
            ];
            if (!byJob.isEmpty()) { return byJob[0]; }
        }


        if (recordId != null && templateId != null && startedAtMillis != null) {
            Datetime since    = Datetime.newInstance(startedAtMillis).addSeconds(-LOOKBACK_SECONDS);
            String   parentId = String.valueOf(recordId);
            Id       userId   = UserInfo.getUserId();
            List<x360dc__X360_Document_Manager__c> byRecord = [
                SELECT Id, Name, x360dc__Status__c, x360dc__Fail_Reason__c, x360dc__Document_Version_Id__c
                FROM   x360dc__X360_Document_Manager__c
                WHERE  x360dc__Parent_Record_Id__c = :parentId
                  AND  x360dc__Template__c = :templateId
                  AND  CreatedById = :userId
                  AND  CreatedDate >= :since
                WITH USER_MODE
                ORDER BY CreatedDate DESC
                LIMIT 1
            ];
            if (!byRecord.isEmpty()) { return byRecord[0]; }
        }
        return null;
    }


    


    // ──────────────────────────────────────────────────────────────────────────
    // Address wrapper (Opportunity templates)
    // ──────────────────────────────────────────────────────────────────────────


    /**
     * @description Loads the Opportunity's Account addresses and packs them into the wrapper.
     *              Returns a JSON object string; keys are documented at the top of the class.
     */
    @TestVisible
    private static String buildWrapperJson(Id recordId) {
        List<Opportunity> opps = [
            SELECT Id, AccountId, Account.Name
            FROM   Opportunity
            WHERE  Id = :recordId
            WITH USER_MODE
            LIMIT 1
        ];
        if (opps.isEmpty()) {
            throw new AuraHandledException('Opportunity not found or not accessible.');
        }
        Opportunity opp = opps[0];

		List<Guarantor_Co_Applicant__c> gaurantorCoApplicantList = [SELECT Id,Customer__c FROM Guarantor_Co_Applicant__c WHERE Credit_Application__c =:opp.id ];
        Set<Id> custoerIdSet = new Set<Id>();
        // Added by Zahid
        List<Primary_Applicant__c> primaryApplicants = [SELECT Customer__c FROM Primary_Applicant__c WHERE Loan_Application__c = :opp.Id WITH USER_MODE];
        for (Primary_Applicant__c pa : primaryApplicants) {
            if (pa.Customer__c != null) {
                custoerIdSet.add(pa.Customer__c);
            }
        }
        // End by Zahid
        for (Guarantor_Co_Applicant__c gca : gaurantorCoApplicantList) {
            custoerIdSet.add(gca.Customer__c);
        }

		List<Map<String, Object>> allAddresses   = new List<Map<String, Object>>();
        List<Map<String, Object>> ownedAddresses = new List<Map<String, Object>>();
        List<Map<String, Object>> commnuicationAddresses = new List<Map<String, Object>>();
        Integer allSNo   = 1;
        Integer ownedSNo = 1;
        if (opp.AccountId != null) {
            
            for (Address__c a : [
                SELECT Id, Name, Address__c, Landmark__c, City__c, State__c, Pin__c,
                       Address_Type__c,Customer__r.Preferred_Communication_Address__c, Property_Type__c, Ownership_Type__c, Complete_Address__c,
                       Customer__r.Name
                FROM   Address__c
                WHERE  Customer__c IN :custoerIdSet
                WITH USER_MODE
                ORDER BY CreatedDate DESC
            ]) {
                allAddresses.add(toRow(a, opp.Account.Name, allSNo));
                allSNo++;
                if (a.Property_Type__c == OWNED_PROPERTY_TYPE && (ownedAddresses.isEmpty() || ownedAddresses.size() < 1)) {
                    
                    ownedAddresses.add(toRow(a, opp.Account.Name, ownedSNo));
                    ownedSNo++;
                }
                if (a.Address_Type__c == a.Customer__r.Preferred_Communication_Address__c) {
                    commnuicationAddresses.add(toRow(a, opp.Account.Name, ownedSNo));
                }
            }
        }
         List<Map<String, Object>> customerReferences = new List<Map<String, Object>>();
        Integer refSNo = 1;
        for (Customer_Reference__c r : [
            SELECT Id, Name, Relationship_with_Applicant__c, Address__c, City__c, State__c, Pin_Code__c, Mobile__c
            FROM   Customer_Reference__c
            WHERE  Credit_Application__c = :opp.Id
            WITH USER_MODE
            ORDER BY CreatedDate
        ]) {
            customerReferences.add(toReferenceRow(r, refSNo));
            refSNo++;
        }
        String customerPhotoUrl = '';
        List<Map<String, Object>> fileUrl = new List<Map<String, Object>>();
        String searchText = '%' + 'Customer photograph' + '%';
        List<NEILON__File__c> NeilonFilesList = [SELECT Id,NEILON__File_Presigned_URL__c FROM NEILON__File__c WHERE Document__r.DocType__c Like : searchText AND NEILON__Opportunity__c =:opp.Id LIMIT 1];
        if(NeilonFilesList.size() > 0){
            customerPhotoUrl = NeilonFilesList[0].NEILON__File_Presigned_URL__c;
            fileUrl.add(new Map<String, Object>{
                'url' =>customerPhotoUrl
                    });
        }
        List<LMS_Business_Date__c> lmsBusinessList  = [Select id,Name,Current_Date__c from LMS_Business_Date__c ORDER BY CREATEDDATE DESC LIMIT 1 ];
        String lmsDate = '';
        if(lmsBusinessList.size() > 0){
            Date d = lmsBusinessList[0].Current_Date__c;
            
            lmsDate = d != null
                ? Datetime.newInstance(d.year(), d.month(), d.day()).format('dd/MM/yyyy')
                : '';
        }  
      
			Map<String, Object> wrapper = new Map<String, Object>{
            'X360ID.ownedPropertyAddresses' => ownedAddresses,
           	'X360ID.commnuicationAddresses' => commnuicationAddresses,
            'X360ID.accountAddresses'       => allAddresses,
            'X360ID.ownedPropertyCount'     => ownedAddresses.size(),
            'X360ID.customerReferences'     => customerReferences,
            'X360ID.customerReferenceCount' => customerReferences.size(),
			'X360ID.customerPhotoUrl' => customerPhotoUrl,
            'X360ID.lmsDate'            => lmsDate
                };
        return JSON.serialize(wrapper);
    }


    /**
     * @description Flattens one Address__c into the keys used by the Word template.
     *              Blank values are emitted as empty strings so tags render blank, not "null".
     */
    private static Map<String, Object> toRow(Address__c a, String accountName,Integer sNo) {
        String ownerName = a.Customer__r != null && String.isNotBlank(a.Customer__r.Name)
            ? a.Customer__r.Name
            : accountName;
        return new Map<String, Object>{
            'SNo'              =>sNo,
            'addressId'         => a.Id,
            'propertyOwnerName' => blankIfNull(ownerName),
            'address'           => blankIfNull(a.Address__c),
            'landmark'          => blankIfNull(a.Landmark__c),
            'city'              => blankIfNull(a.City__c),
            'state'             => blankIfNull(a.State__c),
            'pin'               => blankIfNull(a.Pin__c),
            'addressType'       => blankIfNull(a.Address_Type__c),
            'propertyType'      => blankIfNull(a.Property_Type__c),
            'ownershipType'     => blankIfNull(a.Ownership_Type__c),
            'completeAddress'   => blankIfNull(a.Complete_Address__c)
        };
    }
    private static Map<String, Object> toReferenceRow(Customer_Reference__c r, Integer sNo) {
        return new Map<String, Object>{
            'SNo'                            => sNo,
            'Name'                           => blankIfNull(r.Name),
            'Relationship_with_Applicant__c' => blankIfNull(r.Relationship_with_Applicant__c),
            'Address__c'                     => blankIfNull(r.Address__c),
            'City__c'                        => blankIfNull(r.City__c),
            'State__c'                       => blankIfNull(r.State__c),
            'Pin_Code__c'                    => blankIfNull(r.Pin_Code__c),
            'Mobile__c'                      => blankIfNull(r.Mobile__c)
        };
            }        


    private static String blankIfNull(String value) {
        return value == null ? '' : value;
    }


    private static String resolveContentDocumentId(String versionIdText) {
        if (String.isBlank(versionIdText)) { return null; }
        try {
            Id cvId = Id.valueOf(versionIdText);
            for (ContentVersion cv : [
                SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cvId WITH USER_MODE LIMIT 1
            ]) {
                return cv.ContentDocumentId;
            }
        } catch (Exception e) {
            return null;
        }
        return null;
    }
    @TestVisible
    private static String buildWrapperJsonForTemplate(Id recordId, Id templateId) {
        String wrapperType = resolveWrapperType(templateId);
                System.debug('<<<<'+wrapperType+'   '+CREDIT_DIS_MEMO+'>>>>');


        if (wrapperType == WRAPPER_LOAN_KIT) {
            return loanKitWrapperMapping(recordId);
        }
        if (wrapperType == WRAPPER_CREDIT_FACILITY) {
            return buildCreditFacilityWrapperJson(recordId);
        }
        if (wrapperType == KFS_TEMP) {
            return buildKFSWrapperJson(recordId);
        }
        
        if (wrapperType == WRAPPER_LAP_APP_FORM) {
            return LAPAppFormEntityDataSet.getWrapperJson(recordId);
        }
        if (wrapperType == WRAPPER_LAP_FACILITY_AGREEMENT) {
            return LAPCreditFacilityAgreementDataSet.getWrapperJson(recordId);
        }
        if (wrapperType == CREDIT_DIS_MEMO) {
            System.debug(wrapperType+'   '+wrapperType);
            return JSON.serialize(LAPCreditDisbursalMemoDataSet.getData(recordId));
        }
        if (wrapperType == WRAPPER_HDFC_LIFE_LAP) {
            return HDFCLifeInsuranceLAPDataSet.getWrapperJson(recordId);
        }
        if (wrapperType == WRAPPER_ICICI_LOMBARD_LAP) {
            return HDFCLifeInsuranceLAPDataSet.getIciciLombardLapWrapperJson(recordId);
        }
        if (wrapperType == WRAPPER_ICICI_PRU_LAP) {
            return HDFCLifeInsuranceLAPDataSet.getIciciPruLapWrapperJson(recordId);
        }
        if (wrapperType == WRAPPER_KOTAK_LIFE_LAP) {
            return HDFCLifeInsuranceLAPDataSet.getKotakLifeLapWrapperJson(recordId);
        }
        return buildWrapperJson(recordId);
    }


    private static String resolveWrapperType(Id templateId) {
        if (templateId != null) {
            for (x360dc__Template__c t : [
                SELECT Name, x360dc__SObject_Name__c FROM x360dc__Template__c WHERE Id = :templateId WITH USER_MODE LIMIT 1
            ]) {
                // Template name is checked before the template object: the Loan Agreement and the
                // KFS templates both sit on Credit_Facility__c but need different data sets.
                String name = String.isBlank(t.Name) ? '' : t.Name.trim().toLowerCase();
                // Checked first: these names also contain 'lap'. Object check + 'lap' word keep the UBL templates unchanged.
                String lapInsuranceWrapper = resolveLapInsuranceWrapper(t.Name, t.x360dc__SObject_Name__c);
                if (lapInsuranceWrapper != null) {
                    return lapInsuranceWrapper;
                }
                // Spaces, '_', '-' and '.' are ignored, so 'LAPCreditFacilityAgreement' matches too.
                if (name.contains('lap') && name.replaceAll('[ _.-]', '').contains('facilityagreement')) {
                    return WRAPPER_LAP_FACILITY_AGREEMENT;
                }
                if (name.startsWith(LOAN_KIT_TEMPLATE_NAME_PREFIX)) {
                    return WRAPPER_LOAN_KIT;
                }
                if (name.contains('app form') && name.contains('lap')) {
                    return WRAPPER_LAP_APP_FORM;
                }
                if (name.startsWith(CREDIT_DIS_MEMO)) {
                    return CREDIT_DIS_MEMO;
                }
                if (name.startsWith(KFS_TEMP)) {
                    return KFS_TEMP;
                }
                String key = String.isBlank(t.x360dc__SObject_Name__c) ? '' : t.x360dc__SObject_Name__c.trim().toLowerCase();
                if (TEMPLATE_OBJECT_WRAPPER_MAP.containsKey(key)) {
                    return TEMPLATE_OBJECT_WRAPPER_MAP.get(key);
                }
            }
        }
        return DEFAULT_WRAPPER;
    }

    /** Returns the LAP insurance wrapper for a template name + object, or null when it is not one (see LAP_INSURANCE_TEMPLATE_KEYS). */
    @TestVisible
    private static String resolveLapInsuranceWrapper(String templateName, String sObjectName) {
        if (String.isBlank(templateName) || !'Insurance__c'.equalsIgnoreCase(String.isBlank(sObjectName) ? '' : sObjectName.trim())) {
            return null;
        }
        String name = templateName.trim().toLowerCase();
        if (!LAP_WORD.matcher(name).find()) {
            return null;
        }
        String compact = name.replaceAll('[\\s_.\\-]', '');
        for (String key : LAP_INSURANCE_TEMPLATE_KEYS.keySet()) {
            if (compact.contains(key)) {
                return LAP_INSURANCE_TEMPLATE_KEYS.get(key);
            }
        }
        return null;
    }


	
 
    @TestVisible
    private static String buildKFSWrapperJson(Id creditFacilityId) {
        List<Credit_Facility__c> facilities = [
            SELECT Id, Credit_Application__c
            FROM   Credit_Facility__c
            WHERE  Credit_Application__c = :creditFacilityId
            WITH USER_MODE
            LIMIT 1
        ];
       List<Repayment_Details__c> repaymentDetails = [SELECT Id,Disbursal_Date__c FROM Repayment_Details__c WHERE Credit_Facility__c =:facilities[0].id  ORDER BY CREATEDDATE DESC LIMIT 1];
        String Disbursal_Date = '';
        if(repaymentDetails.size() > 0 ){
            Date d = repaymentDetails[0].Disbursal_Date__c;
            
            Disbursal_Date = d != null
                ? Datetime.newInstance(d.year(), d.month(), d.day()).format('dd/MM/yyyy')
                : '';
                }        return JSON.serialize(new Map<String, Object>{
                    'X360ID.Disbursal_Date'             => Disbursal_Date
                        });

    }

    // REMOVED: buildRepaymentWrapperJson(Id recordId) poora method hata diya


    // ===================== NEW METHOD START: buildCreditFacilityWrapperJson =====================
    /**
     * @description Banking Summary, Credit Conditions and Guarantor / Co-Applicant rows of the
     *              Credit Facility's Credit Application (Opportunity). None of the three objects
     *              has a lookup to Credit_Facility__c; all three look up to the Opportunity.
     */
   @TestVisible
    private static String buildCreditFacilityWrapperJson(Id creditFacilityId) {
        List<Credit_Facility__c> facilities = [
            SELECT Id, Credit_Application__c
            FROM   Credit_Facility__c
            WHERE  Id = :creditFacilityId
            WITH USER_MODE
            LIMIT 1
        ];
        if (facilities.isEmpty()) {
            throw new AuraHandledException('Credit Facility not found or not accessible.');
        }
        Id creditApplicationId = facilities[0].Credit_Application__c;


        List<Map<String, Object>> bankingSummary   = new List<Map<String, Object>>();
        List<Map<String, Object>> creditConditions = new List<Map<String, Object>>();
        List<Map<String, Object>> guarantors       = new List<Map<String, Object>>();


        if (creditApplicationId != null) {
            bankingSummary   = queryRows('Banking_Summary__c',        BANKING_SUMMARY_FIELDS,  'Credit_Application__c', creditApplicationId, 'CreatedDate DESC', 1);
            creditConditions = queryRows('CreditConditions__c',       CREDIT_CONDITION_FIELDS, 'CreditApplication__c',  creditApplicationId, 'CreatedDate', 2000);
            guarantors       = queryRows('Guarantor_Co_Applicant__c', GUARANTOR_FIELDS,        'Credit_Application__c', creditApplicationId, 'CreatedDate', 2000);
        }


        return JSON.serialize(new Map<String, Object>{
            'X360ID.bankingSummary'             => bankingSummary,
            'X360ID.bankingSummaryCount'        => bankingSummary.size(),
            'X360ID.creditConditions'           => creditConditions,
            'X360ID.creditConditionsCount'      => creditConditions.size(),
            'X360ID.guarantorCoApplicants'      => guarantors,
            'X360ID.guarantorCoApplicantsCount' => guarantors.size()
        });
    }


    // ──────────────────────────────────────────────────────────────────────────
    // Loan Kit wrapper (Loan Agreement templates on Credit_Facility__c)
    // ──────────────────────────────────────────────────────────────────────────


    /**
     * @description Data sets the Loan Agreement template cannot reach with a sub-query: they are
     *              children of the Credit Facility's Credit Application (Opportunity), not of the
     *              Credit Facility itself. Tags available in the Word template:
     *                {#X360ID.authorizedSignatories}{Name} {Designation_of_Authorized_Signatory__c}{/X360ID.authorizedSignatories}
     *                {#X360ID.guarantorCoApplicants}{Organization_constitution__c}{/X360ID.guarantorCoApplicants}
     *                {#X360ID.bankingSummary}{BankACNo__c} {Account_Holder_Name__c}{/X360ID.bankingSummary}
     *              plus X360ID.authorizedSignatoriesCount, X360ID.guarantorCoApplicantsCount and
     *              X360ID.bankingSummaryCount.
     */
    @TestVisible
    private static String loanKitWrapperMapping(Id creditFacilityId) {
        List<Credit_Facility__c> facilities = [
            SELECT Id, Credit_Application__c, Credit_Application__r.AccountId,
                   Credit_Application__r.Account.Preferred_Communication_Address__c
            FROM   Credit_Facility__c
            WHERE  Id = :creditFacilityId
            WITH USER_MODE
            LIMIT 1
        ];
        if (facilities.isEmpty()) {
            throw new AuraHandledException('Credit Facility not found or not accessible.');
        }
        Id creditApplicationId = facilities[0].Credit_Application__c;
        Id accountId           = facilities[0].Credit_Application__r?.AccountId;
        String prefAddressType = facilities[0].Credit_Application__r?.Account?.Preferred_Communication_Address__c;

        List<Map<String, Object>> signatories     = new List<Map<String, Object>>();
        List<Map<String, Object>> guarantors      = new List<Map<String, Object>>();
        List<Map<String, Object>> bankingSummary  = new List<Map<String, Object>>();
        List<Map<String, Object>> coApplicants    = new List<Map<String, Object>>();
        List<Map<String, Object>> borrowerAddress = new List<Map<String, Object>>();
        List<List<Map<String, Object>>> coBorrowerSlots = new List<List<Map<String, Object>>>();
        for (Integer s = 0; s < 5; s++) { coBorrowerSlots.add(new List<Map<String, Object>>()); }

        if (creditApplicationId != null) {
            // Signatories: active ones of the loan's Primary Applicant, numbered 1..n (Conga TestAuthPrimary + ROW_NUMBER)
            List<Primary_Applicant__c> primary = [
                SELECT Id FROM Primary_Applicant__c
                WHERE  Loan_Application__c = :creditApplicationId
                WITH USER_MODE LIMIT 1
            ];
            String primaryId = primary.isEmpty() ? null : String.valueOf(primary[0].Id);
            Integer sn = 1;
            for (Map<String, Object> row : queryRows('AuthorizedSignatory__c', LOAN_KIT_SIGNATORY_FIELDS,
                                                     'Loan_Application__c', creditApplicationId, 'CreatedDate', 2000)) {
                if (str(row.get('IsActive')) == 'true' && primaryId != null && str(row.get('PrimaryApplicantId')) == primaryId) {
                    row.put('SNo', sn++);
                    signatories.add(row);
                }
            }

            guarantors     = queryRows('Guarantor_Co_Applicant__c', LOAN_KIT_GUARANTOR_FIELDS, 'Credit_Application__c', creditApplicationId, 'CreatedDate', 2000);
            bankingSummary = queryRows('Banking_Summary__c',        LOAN_KIT_BANKING_FIELDS,   'Credit_Application__c', creditApplicationId, 'CreatedDate', 2000);

            // Co-applicants (execution table, Conga CoApp: Type__c = 'Co-Applicant'; NA when Individual)
            // and KFS co-borrower boxes C0..C4 (Conga launcher: RecordType 'Co-Applicant', one record per box)
            Integer n = 1, slot = 0;
            for (Map<String, Object> row : queryRows('Guarantor_Co_Applicant__c', LOAN_KIT_COAPP_FIELDS,
                                                     'Credit_Application__c', creditApplicationId, 'CreatedDate', 2000)) {
                Boolean individual = str(row.get('Constitution')) == 'Individual';
                if (str(row.get('Type')) == 'Co-Applicant') {
                    coApplicants.add(new Map<String, Object>{
                        'SNo'             => n++,
                        'CustomerName'    => str(row.get('CustomerName')),
                        'Constitution'    => str(row.get('Constitution')),
                        'AuthName'        => individual ? 'NA' : str(row.get('AuthName')),
                        'AuthDesignation' => individual ? 'NA' : str(row.get('AuthDesignation'))
                    });
                }
                if (str(row.get('RecordTypeName')) == 'Co-Applicant' && slot < 5) {
                    coBorrowerSlots[slot++].add(new Map<String, Object>{
                        'Constitution' => str(row.get('Constitution')),
                        'Name'         => str(row.get('CustomerName')),
                        'Address'      => str(row.get('Address')),
                        'PAN'          => str(row.get('PAN'))
                    });
                }
            }

            // Borrower address: Address__c of the account's preferred communication address type (Conga BorrowerAddr)
            if (accountId != null && String.isNotBlank(prefAddressType)) {
                for (Address__c ad : [
                    SELECT Complete_Address__c FROM Address__c
                    WHERE  Customer__c = :accountId AND Address_Type__c = :prefAddressType
                    WITH USER_MODE LIMIT 1
                ]) {
                    borrowerAddress.add(new Map<String, Object>{ 'Complete_Address__c' => str(ad.Complete_Address__c) });
                }
            }
        }
		List<LMS_Business_Date__c> lmsBusinessList  = [Select id,Name,Current_Date__c from LMS_Business_Date__c ORDER BY CREATEDDATE DESC LIMIT 1 ];
        String lmsDate = '';
        if(lmsBusinessList.size() > 0){
            Date d = lmsBusinessList[0].Current_Date__c;
            
            lmsDate = d != null
                ? Datetime.newInstance(d.year(), d.month(), d.day()).format('dd/MM/yyyy')
                : '';
        }  

Map<String, Object> wrapper = new Map<String, Object>{
            'X360ID.authorizedSignatories'      => signatories,
            'X360ID.authorizedSignatoriesCount' => signatories.size(),
            'X360ID.guarantorCoApplicants'      => guarantors,
            'X360ID.guarantorCoApplicantsCount' => guarantors.size(),
            'X360ID.bankingSummary'             => bankingSummary,
            'X360ID.bankingSummaryCount'        => bankingSummary.size(),
            'X360ID.coApplicants'               => coApplicants,
            'X360ID.coApplicantsCount'          => coApplicants.size(),
            'X360ID.borrowerAddress'            => borrowerAddress,
			'X360ID.lmsDate'            => lmsDate
        };
        for (Integer s = 0; s < 5; s++) { wrapper.put('X360ID.coBorrower' + s, coBorrowerSlots[s]); }
        return JSON.serialize(wrapper);
    }


    /**
     * @description Rows of objectName where parentField = parentId. keyToField maps each wrapper
     *              row key to the field path to read (a plain field or one parent hop such as
     *              Customer__r.Name). Blank values become empty strings so tags render blank, not "null".
     */
    private static List<Map<String, Object>> queryRows(String objectName, Map<String, String> keyToField,
                                                       String parentField, Id parentId,
                                                       String orderBy, Integer rowLimit) {
        List<String> fieldPaths = new List<String>(new Set<String>(keyToField.values()));
        String soql = 'SELECT ' + String.join(fieldPaths, ', ')
                    + ' FROM '  + objectName
                    + ' WHERE ' + parentField + ' = :parentId'
                    + ' ORDER BY ' + orderBy
                    + ' LIMIT ' + rowLimit;
        List<SObject> records = Database.queryWithBinds(
            soql, new Map<String, Object>{ 'parentId' => parentId }, AccessLevel.USER_MODE
        );


        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (SObject rec : records) {
            Map<String, Object> row = new Map<String, Object>();
            for (String key : keyToField.keySet()) {
                Object v = getPathValue(rec, keyToField.get(key));
                row.put(key, v == null ? '' : String.valueOf(v));
            }
            rows.add(row);
        }
        return rows;
    }
    /** Reads a field path such as Name or Customer__r.Name; null when a parent in the path is empty. */
    private static Object getPathValue(SObject rec, String path) {
        List<String> parts = path.split('\\.');
        SObject current = rec;
        for (Integer i = 0; i < parts.size() - 1; i++) {
            current = current.getSObject(parts[i]);
            if (current == null) { return null; }
        }
        return current.get(parts[parts.size() - 1]);
    }

    /** Null-safe string for wrapper values (blank renders blank, never "null"). */
    private static String str(Object v) { return v == null ? '' : String.valueOf(v); }
}