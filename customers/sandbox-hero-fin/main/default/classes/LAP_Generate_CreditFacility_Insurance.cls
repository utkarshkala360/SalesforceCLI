public with sharing class LAP_Generate_CreditFacility_Insurance {
    @AuraEnabled
    public static String firstMethod(String facilityid) {
        // Add your first method logic here
        return 'First Apex method executed successfully.';
    }

    @AuraEnabled
    public static String secondMethod(String facilityid) {
        // Add your second method logic here
        return 'Second Apex method executed successfully.';
    }

    @AuraEnabled
    public static String getOpportunity(String facilityid){
        Credit_Facility__c cf = [select id,Credit_Application__c,Loan_Agreement_Date__c,is_changed_loan_kit__c,Signing_Method__c from Credit_Facility__c where id =: facilityid limit 1]; // LAPIC-4321 added Signing_Method__c
        Opportunity opp = [SELECT Id,Type__c,loan_kit_template__c,AccountId,Generate_CAM_SME__c, Date_of_Agreement__c,Account.Type__c,Account.Preferred_Communication_Address__c,
        Name, SalesApproverStatus__c, StageName, CreditApproverStatus__c,Application_Form_Date__c,account.BR_Authority_Letter_Date__c,account.name,
        (select Id, RecordType.Name from Guarantor_Co_Applicants__r )
        FROM Opportunity WHERE Id=:cf.Credit_Application__c ];

        stampManualLoanAgreementDate(cf, opp.StageName); // LAPIC-4321

        string url;    
        url = Label.lapmanualCreditFacilityAgr;
        url = url.replace('{!API_URL}',opp.Generate_CAM_SME__c);
        //url = url.replace('{lapCreditFacility}',Label.LAPCreditFacilityAgreement);	        
        


        APXTConga4__Conga_Merge_Query__c queryid =[select id,APXTConga4__Name__c,name from  APXTConga4__Conga_Merge_Query__c where APXTConga4__Name__c ='lap manual kit gc and co-app'];
        Integer i = 0;
        Integer j = 0;
        for(Guarantor_Co_Applicant__c guaCoApp: opp.Guarantor_Co_Applicants__r){
            if(guaCoApp.RecordType.Name == HeroFinCorpConstants.CoApplicant){
                url+= '[C'+i+']'+queryid.id+'?pv0={!opp.Id}~pv1='+guaCoApp.Id+',';
                i++;
            }
            if(guaCoApp.RecordType.Name == HeroFinCorpConstants.Guarantor){
                url+= '[G'+j+']'+queryid.id+'?pv0={!opp.Id}~pv1='+guaCoApp.Id+',';
                j++;
            }
        }

        url = url.replace('{!cf.id}',cf.id);
        url = url.replace('{!opp.Id}',opp.Id);
        String fileName = Label.Credit_Facility_Loan_Document_Name + ' - '+ cf.id;
        url = url.replace('{fileName}',fileName);
        if(url.endsWith(','))
            url = url.removeEnd(',');        
        url = url.replace('{a.id}',opp.AccountId);
        system.debug('Conga URL----'+url);
        return url;
    }

    @AuraEnabled(cacheable=true)
    public static List<Insurance__c> getInsuranceRecords(Id creditFacilityId) {
        if (creditFacilityId == null) {
            return new List<Insurance__c>();
        }

        return [
            SELECT Id, Name, Insurer_Company_Name__c,Credit_Facility__c
            FROM Insurance__c
            WHERE Credit_Facility__c = :creditFacilityId
            ORDER BY CreatedDate DESC
        ];
    }

    @AuraEnabled
    public static String generateInsuranceForm(Id creditFacilityId,Id insuranceRecordId, String insurerCompanyName) {
        if (creditFacilityId == null || insuranceRecordId == null || String.IsBlank(insurerCompanyName)) {
            throw new AuraHandledException(
                'Credit Facility ID and Insurance Record ID are required.'
            );
        }

        Credit_Facility__c cf = [select id,Credit_Application__c,Credit_Application__r.Generate_CAM_SME__c,Loan_Agreement_Date__c,is_changed_loan_kit__c, Credit_Application__r.Branch__r.LAP_State__c from Credit_Facility__c where id =: creditFacilityId limit 1];//LAPIC-4882 : Credit_Application__r.Service_Delivery_Unit__c 
        //Opportunity opp = [SELECT Id,Type__c,loan_kit_template__c,AccountId,Generate_CAM_SME__c, Date_of_Agreement__c,Account.Type__c,Account.Preferred_Communication_Address__c, Name, SalesApproverStatus__c, StageName, CreditApproverStatus__c,Application_Form_Date__c,account.BR_Authority_Letter_Date__c,account.name FROM Opportunity WHERE Id=:creditFacilityId]; 
        //LAPIC-4882 : Start
        // SP rows only (COR_Number__c set; RoundRobin__c also holds the CPA/Operations groups). Oldest touched first, then touched below, so the SPs rotate.
        Primary_Applicant__c primApp = [SELECT Id, Insurance_SP__c FROM Primary_Applicant__c WHERE Loan_Application__c =: cf.Credit_Application__c LIMIT 1];
        String rrId = ''; // stays blank when the unit has no SP: the form prints without SP details
        if(primApp.Insurance_SP__c == null){
            List<RoundRobin__c> roundrobinList = [SELECT Id FROM RoundRobin__c WHERE Branch_State__c =: cf.Credit_Application__r.Branch__r.LAP_State__c AND COR_Number__c != null ORDER BY LastModifiedDate ASC, Id ASC LIMIT 1];
            if(!roundrobinList.isEmpty()){
                rrId = roundrobinList[0].Id;
                update roundrobinList[0];
            }
            primApp.Insurance_SP__c = rrId;
            update primApp;
        }else{
            rrId = primApp.Insurance_SP__c;
        }
        //LAPIC-4882 : End
        string url;   
        if(insurerCompanyName == 'HDFC Life'){
            url = Label.LAP_HDFCLife;
        }else if(insurerCompanyName == 'Kotak Life'){
            url = Label.LAP_KotakLife;
        }else if(insurerCompanyName == 'ICICI PRUDENTIAL LIFE'){
            url = Label.LAP_ICICIPru;
        }else if(insurerCompanyName == 'ICICI Lombard'){
            url = Label.LAP_ICICILombard;
        }
        String Generate_CAM_SME = String.valueOf(cf.Credit_Application__r.Generate_CAM_SME__c);
        url = url.replace('{!API.Partner_Server_URL_370}',Generate_CAM_SME);
        url = url.replace('{!cf.Id}',creditFacilityId);
        url = url.replace('{!Opportunity.Id}',cf.Credit_Application__c);
        url = url.replace('{!Contact.Id}','');
        url = url.replace('{!Insurance.Id}',insuranceRecordId);
        url = url.replace('{AttachmentId}',insuranceRecordId);
        url = url.replace('{!rr.Id}',rrId);//LAPIC-4882
        String fileName = 'Insurance-'+insurerCompanyName+'-'+insuranceRecordId;
        url = url.replace('{fileName}',fileName);
        //
        if(url.endsWith(','))
            url = url.removeEnd(',');
        
        system.debug('Conga URL----'+url);
        return url;
        //return 'Insurance Form requested for ' + insuranceRecord.Name;
    }

    // LAPIC-4321: stamp the latest LMS business date as Loan Agreement Date on every agreement generation
    // (Manual and E-Sign; same button). Disbursed loans skip this block.
    private static void stampManualLoanAgreementDate(Credit_Facility__c cf, String loanStage) {
        if ((cf.Signing_Method__c == HeroFinCorpConstants.SIGNING_METHOD_MANUAL
                || cf.Signing_Method__c == HeroFinCorpConstants.SIGNING_METHOD_ESIGN)
                && loanStage != HeroFinCorpConstants.PartiallyDisbursed
                && loanStage != HeroFinCorpConstants.Disbursed) {
            LMS_Business_Date__c lmsDate;
            try {
                lmsDate = LmsBusinessDateBannerCtrl.getLMSBusinessDateRec();
            } catch (QueryException qe) {
                lmsDate = null; // no business date record: leave the date untouched, generation still runs
            }
            if (lmsDate != null && lmsDate.Current_Date__c != null
                    && cf.Loan_Agreement_Date__c != lmsDate.Current_Date__c) {
                update new Credit_Facility__c(Id = cf.Id, Loan_Agreement_Date__c = lmsDate.Current_Date__c);
            }
        }
    }
    // LAPIC-4321: End

    // ── InstantDocs path: used by initiateEsignLWC when Label.IsCongaEnabled = 'No' (the LWC decides) ──

    @TestVisible private static final String CF_AGREEMENT_TEMPLATE = 'LAPCreditFacilityAgreement';
    /** Insurer_Company_Name__c (lower case) -> InstantDocs template on Insurance__c. */
    @TestVisible private static final Map<String, String> INSURANCE_TEMPLATES = new Map<String, String>{
        'hdfc life'             => 'LAP_HDFCLife Insurance',
        'icici lombard'         => 'LAP_IciciLombard Insurance',
        'icici prudential life' => 'LAP_ICICIPru Insurance',
        'kotak life'            => 'LAP_KotakLifeInsurance'
    };
    /** Document type sent when the template's type is 'Any'. These LAP documents are PDF. */
    @TestVisible private static final String ANY_DOCUMENT_TYPE = 'PDF';

    /** Loan Agreement button: same Loan Agreement Date stamp (Manual and E-Sign) as getOpportunity, then the LAPCreditFacilityAgreement template. Returns the template name. */
    @AuraEnabled
    public static String generateFacilityAgreementInstantDocs(Id facilityId) {
        if (facilityId == null) {
            throw auraError('Credit Facility ID is required.');
        }
        Credit_Facility__c cf = [SELECT Id, Loan_Agreement_Date__c, Signing_Method__c, Credit_Application__r.StageName
                                 FROM Credit_Facility__c WHERE Id = :facilityId LIMIT 1];
        stampManualLoanAgreementDate(cf, cf.Credit_Application__r?.StageName);
        return generateFromTemplate(facilityId, CF_AGREEMENT_TEMPLATE, 'Credit_Facility__c');
    }

    /** Insurance row action: the insurer's template, generated on the Insurance__c record. Returns the template name. */
    @AuraEnabled
    public static String generateInsuranceFormInstantDocs(Id insuranceRecordId, String insurerCompanyName) {
        if (insuranceRecordId == null || String.isBlank(insurerCompanyName)) {
            throw auraError('Insurance Record ID and Insurer Company Name are required.');
        }
        String templateName = INSURANCE_TEMPLATES.get(insurerCompanyName.trim().toLowerCase());
        if (templateName == null) {
            throw auraError('No InstantDocs template is set up for insurer "' + insurerCompanyName + '".');
        }
        return generateFromTemplate(insuranceRecordId, templateName, 'Insurance__c');
    }

    private static String generateFromTemplate(Id recordId, String templateName, String objectApiName) {
        x360dc__Template__c template = findInstantDocsTemplate(templateName, objectApiName);
        InstantDocsCustomDocController.generateDocument(recordId, template.Id, resolveDocumentType(template));
        return template.Name;
    }

    /** Newest active template with this exact name on this object (same filters as idBtnLauncher, no wildcards). */
    @TestVisible
    private static x360dc__Template__c findInstantDocsTemplate(String templateName, String objectApiName) {
        List<x360dc__Template__c> templates = [
            SELECT Id, Name, x360dc__Document_Type__c
            FROM   x360dc__Template__c
            WHERE  Name = :templateName
              AND  x360dc__SObject_Name__c = :objectApiName
              AND  x360dc__IsActive__c = true
            WITH USER_MODE
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];
        if (templates.isEmpty()) {
            throw auraError('No active InstantDocs template "' + templateName + '" found for ' + objectApiName + '.');
        }
        return templates[0];
    }

    /** Template's own document type; 'Any' becomes PDF. A blank type stops the generation. */
    @TestVisible
    private static String resolveDocumentType(x360dc__Template__c template) {
        String documentType = template.x360dc__Document_Type__c == null ? '' : template.x360dc__Document_Type__c.trim();
        if (String.isBlank(documentType)) {
            throw auraError('Template "' + template.Name + '" has no Document Type set.');
        }
        return documentType.equalsIgnoreCase('Any') ? ANY_DOCUMENT_TYPE : documentType;
    }

    private static AuraHandledException auraError(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }
}