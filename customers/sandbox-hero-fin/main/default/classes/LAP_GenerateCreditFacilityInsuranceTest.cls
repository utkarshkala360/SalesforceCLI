@IsTest
private class LAP_GenerateCreditFacilityInsuranceTest {

    private static Id creditFacilityId;
    private static Id opportunityId;
    private static Id insuranceId;

    @TestSetup
    static void setupTestData() {

        LMS_Business_Date__c lms = new LMS_Business_Date__c();
        lms.Current_Date__c= system.today();
        insert lms;

        Profile  p = [select id from Profile where Name='Credit Approver' limit 1];
        user Credusr = new User();
        Credusr.FirstName='Test';
        Credusr.MiddleName='Kumar';
        Credusr.LastName='Singh';
        Credusr.Alias='tsKs12';
        Credusr.Email='test@gmail.com';
        Credusr.Username='testcredit1289@cyz.com';
        Credusr.CommunityNickname='TestKing12';
        Credusr.ProfileId=p.id;
        Credusr.IsActive=True;
        Credusr.TimeZoneSidKey = 'America/Phoenix'; // Required
        Credusr.LocaleSidKey = 'en_US'; // Required
        Credusr.EmailEncodingKey = 'ISO-8859-1'; // Required
        Credusr.LanguageLocaleKey = 'en_US';
        insert Credusr;

        // Required by SecuritiesTriggerHelper.fetchApprover on Securities__c insert
        ApprovalMatrix__c apx=new  ApprovalMatrix__c(Active__c = true,Product__c=HeroFinCorpConstants.Producttype_PL,Approver_Type__c ='Valuation',Approver_SubType__c='L1',Max_Amount_Perc__c=100,MinAmountPerc__c=0,User__c =Credusr.Id);
        insert apx;

        Account acc = new Account(
            FirstName = 'John',
            LastName = 'Doe',
            DOB__c = Date.today().addYears(-30),
            PAN__c = 'ABCDE1234F',
            RecordTypeId = HeroFinCorpConstants.IndividualAccountId ,
            Educational_Qualification__c = 'MBA',
            Occupation_Type__pc = 'SALARIED',
            CurrentPinCode__c='441501'
        );
        insert acc;
        
        Home_Branch_Master__c hbm = new Home_Branch_Master__c();
        hbm.Name = 'DELHI';
        hbm.Code__c = '2';
        hbm.Geo_State__c = 'DELHI';
        hbm.Is_Branch__c = true;
        hbm.LAP_State__c = 'DELHI';
        hbm.LMS_Region__c = 'NORTH';
        hbm.Branch_Type__c = 'HUB';
        insert hbm;
        
        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            StageName = 'Prospecting',
            CloseDate = Date.today(),
            AccountId = acc.Id,
            Requested_Loan_Amount__c = 6000000,
            HFCL_LOB__c = 'LAP',
            Product_Line__c = 'LAP',
            Branch__c = hbm.Id
        );
        insert opp;
        
        Product2 pro = new Product2();
        pro.Name = 'SME-WCTL-GLP-WORKING CAPITAL TERM LOAN UNSEC-0.00';
        pro.Product_Category__c = 'WORKING CAPITAL TERM LOAN UNSEC';
        pro.FinnOne_Scheme_ID__c = 12345678;
        pro.FinnOne_Product_flag__c= 'LAP';
        pro.Credit_Policies__c = 'General Lending Policy';
        pro.ProductCode= 'LAP';
        pro.Secuerd_unsecured__c= 'Secured';
        pro.Fund_Non_Fund__c = 'Fund';
        pro.Branch_Type__c = 'Hub';
        pro.recordtypeId = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('LAP').getRecordTypeId();
        pro.scheme__c='WORKING CAPITAL TERM LOAN UNSEC';
        pro.Advance_EMI__c = 0.00;
        pro.Family ='LAP';
        pro.IsActive = true;
        pro.Foreclosure__c = 2;
        pro.Foreclosure_Lock_in_Period__c = 1;
        pro.Foreclosure_Deviation__c = 2;
        insert pro; 
        
        
        Credit_Facility__c  cf = new Credit_Facility__c(Name = 'test',Credit_Application__c=opp.id,Product__c = pro.id,Product_Master__c = pro.id,Product_Category__c = 'WORKING CAPITAL TERM LOAN UNSEC',ACtive__c = true,Sanctioned_Loan_amount__c = 2500000,Required_Loan_Amount__c = 10000000,Insurance_Handling_Life__c = 'Add to Loan',LMS_Facility_Id__c = 'CF12345',
                                                        RecordTypeId = HeroFinCorpConstants.SMEFacilityRecordTypeId,Credit_Policies__c = 'General Lending Policy',Scheme__c = 'WORKING CAPITAL TERM LOAN UNSEC',Proposed_Foreclosure__c = 2,Proposed_Foreclosure_Lock_in_Period__c = 1, Sanction_Tenure_Months__c = 48,
                                                        Primary_Collateral_Type__c = 'Residential');
        insert cf; 
        
        Location_Mapping__c LM = new Location_Mapping__c();
        LM.Pin_Code__c='441501';
        LM.State__c='MAHARASHTRA';
            LM.Zone__c='West';
            LM.City__c='Nagpur';
        insert LM;
        
        Securities__c sm = new Securities__c();
        sm.Pin_Code__c='441501';
        sm.Opportunity__c=opp.id;
        insert sm; 
        
        APXTConga4__Conga_Merge_Query__c ndf = new APXTConga4__Conga_Merge_Query__c();
         ndf.APXTConga4__Name__c='lap manual kit gc and co-app';
        insert ndf;

        // LAPIC-4882: generateInsuranceForm needs an SP (COR_Number__c set) for the branch's LAP state
        insert new RoundRobin__c(Name = 'Test SP', Branch_State__c = hbm.LAP_State__c, COR_Number__c = 'COR123');

        Test.Starttest();
        Insurance__c ins = new Insurance__c();
        ins.Mother_s_Maiden_Name__c = 'test';
        ins.Member_First_Name_and_Middle_Name__c = 'tst111';
        ins.Member_Last_Name__c = 'user';
        ins.Member_SFDC_Profile__c = acc.Id;
        ins.Insurer_Company_Name__c = 'HDFC Life';
        ins.Insurance_Policy_Code__c='CD000173';
        ins.Loan_Application__c = opp.Id;
        ins.Gross_Premium__c = 1000;
        ins.Sum_Assured_INR__c = 2000;
        ins.Insurance_Policy_Name__c='Credit Life';
        ins.Insurer_Company_Regional_Office__c = 'East';
        ins.Any_Preexisting_Disease__c = 'No';
        ins.Partner_Customer_ID__c = '123';
        ins.Tenure__c = 10;
        ins.Security_Master__c=sm.id;
        ins.Gross_Annual_Income__c=500000;
        ins.Member_SFDC_Profile__c = acc.Id;
        ins.Number_of_Beneficiaries__c  = 1;
        ins.Credit_Facility__c = cf.Id;
        //ins.Risk_Term__c
        INSERT ins;  
        Test.stopTest(); 
    }

    // Helper method to retrieve test records
    private static Credit_Facility__c getTestFacility() {
        return [
            SELECT Id, Credit_Application__c
            FROM Credit_Facility__c
            LIMIT 1
        ];
    }

    private static Insurance__c getTestInsurance() {
        return [
            SELECT Id, Credit_Facility__c, Insurer_Company_Name__c
            FROM Insurance__c
            LIMIT 1
        ];
    }

    // Test firstMethod
    @IsTest
    static void testFirstMethod() {

        Test.startTest();
        String result =
            LAP_Generate_CreditFacility_Insurance.firstMethod('TEST');
        Test.stopTest();

        System.assertEquals(
            'First Apex method executed successfully.',
            result
        );
    }

    // Test secondMethod
    @IsTest
    static void testSecondMethod() {

        Test.startTest();
        String result =
            LAP_Generate_CreditFacility_Insurance.secondMethod('TEST');
        Test.stopTest();

        System.assertEquals(
            'Second Apex method executed successfully.',
            result
        );
    }

    // Test getOpportunity
    @IsTest
    static void testGetOpportunity() {

        Credit_Facility__c cf = getTestFacility();

        Test.startTest();
        String result =
            LAP_Generate_CreditFacility_Insurance.getOpportunity(
                String.valueOf(cf.Id)
            );
        Test.stopTest();

        System.assertNotEquals(
            null,
            result,
            'Conga URL should be returned.'
        );
    }

    // Test getInsuranceRecords with a valid Credit Facility
    @IsTest
    static void testGetInsuranceRecords() {

        Credit_Facility__c cf = getTestFacility();

        Test.startTest();
        List<Insurance__c> result =
            LAP_Generate_CreditFacility_Insurance.getInsuranceRecords(
                cf.Id
            );
        Test.stopTest();

        System.assertEquals(1, result.size());
        System.assertEquals(
            cf.Id,
            result[0].Credit_Facility__c
        );
        System.assertEquals(
            'HDFC Life',
            result[0].Insurer_Company_Name__c
        );
    }

    // Test getInsuranceRecords with a null ID
    @IsTest
    static void testGetInsuranceRecordsNull() {

        Test.startTest();
        List<Insurance__c> result =
            LAP_Generate_CreditFacility_Insurance.getInsuranceRecords(
                null
            );
        Test.stopTest();

        System.assertNotEquals(null, result);
        System.assertEquals(0, result.size());
    }

    // Test HDFC Life insurance form
    @IsTest
    static void testGenerateHDFCLifeForm() {

        Credit_Facility__c cf = getTestFacility();
        Insurance__c insurance = getTestInsurance();

        Test.startTest();
        String result =
            LAP_Generate_CreditFacility_Insurance.generateInsuranceForm(
                cf.Id,
                insurance.Id,
                'HDFC Life'
            );
        Test.stopTest();

        System.assertNotEquals(
            null,
            result,
            'HDFC Life URL should be returned.'
        );
    }

    // Test Kotak Life insurance form
    @IsTest
    static void testGenerateKotakLifeForm() {

        Credit_Facility__c cf = getTestFacility();
        Insurance__c insurance = getTestInsurance();

        Test.startTest();
        String result =
            LAP_Generate_CreditFacility_Insurance.generateInsuranceForm(
                cf.Id,
                insurance.Id,
                'Kotak Life'
            );
        Test.stopTest();

        System.assertNotEquals(null, result);
    }

    // Test ICICI Prudential Life insurance form
    @IsTest
    static void testGenerateICICIPrudentialForm() {

        Credit_Facility__c cf = getTestFacility();
        Insurance__c insurance = getTestInsurance();

        Test.startTest();
        String result =
            LAP_Generate_CreditFacility_Insurance.generateInsuranceForm(
                cf.Id,
                insurance.Id,
                'ICICI PRUDENTIAL LIFE'
            );
        Test.stopTest();

        System.assertNotEquals(null, result);
    }

    // Test ICICI Lombard insurance form
    @IsTest
    static void testGenerateICICILombardForm() {

        Credit_Facility__c cf = getTestFacility();
        Insurance__c insurance = getTestInsurance();

        Test.startTest();
        String result =
            LAP_Generate_CreditFacility_Insurance.generateInsuranceForm(
                cf.Id,
                insurance.Id,
                'ICICI Lombard'
            );
        Test.stopTest();

        System.assertNotEquals(null, result);
    }

    // Test validation when Credit Facility ID is null
    @IsTest
    static void testGenerateInsuranceNullFacilityId() {

        Insurance__c insurance = getTestInsurance();

        Test.startTest();

        Boolean exceptionThrown = false;

        try {
            LAP_Generate_CreditFacility_Insurance.generateInsuranceForm(
                null,
                insurance.Id,
                'HDFC Life'
            );
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }

        Test.stopTest();

        System.assertEquals(
            true,
            exceptionThrown,
            'An exception should be thrown for a null facility ID.'
        );
    }

    // Test validation when Insurance Record ID is null
    @IsTest
    static void testGenerateInsuranceNullInsuranceId() {

        Credit_Facility__c cf = getTestFacility();

        Test.startTest();

        Boolean exceptionThrown = false;

        try {
            LAP_Generate_CreditFacility_Insurance.generateInsuranceForm(
                cf.Id,
                null,
                'HDFC Life'
            );
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }

        Test.stopTest();

        System.assertEquals(true, exceptionThrown);
    }

    // Test validation when insurer company name is blank
    @IsTest
    static void testGenerateInsuranceBlankInsurer() {

        Credit_Facility__c cf = getTestFacility();
        Insurance__c insurance = getTestInsurance();

        Test.startTest();

        Boolean exceptionThrown = false;

        try {
            LAP_Generate_CreditFacility_Insurance.generateInsuranceForm(
                cf.Id,
                insurance.Id,
                ''
            );
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }

        Test.stopTest();

        System.assertEquals(true, exceptionThrown);
    }

    // LAPIC-4321: Manual CF - Loan_Agreement_Date__c set to LMS business date; second call does no update
    @IsTest
    static void testGetOpportunityManualSetsAgreementDate() {

        Credit_Facility__c cf = getTestFacility();
        creditFacilityTriggerHandler.stopCfTrigger = true; // setup only: the full CF trigger here alone exceeds 100 SOQL
        update new Credit_Facility__c(Id = cf.Id, Signing_Method__c = 'Manual', Reason_to_switch_E_Sign_to_manual__c = 'Test reason', Loan_Agreement_Date__c = null);
        creditFacilityTriggerHandler.stopCfTrigger = false;
        Date lmsDate = [SELECT Current_Date__c FROM LMS_Business_Date__c LIMIT 1].Current_Date__c;

        Test.startTest();
        String result = LAP_Generate_CreditFacility_Insurance.getOpportunity(String.valueOf(cf.Id));
        Integer dmlAfterFirst = Limits.getDmlStatements();
        LAP_Generate_CreditFacility_Insurance.getOpportunity(String.valueOf(cf.Id));
        Integer dmlAfterSecond = Limits.getDmlStatements();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Conga URL should be returned.');
        System.assertEquals(lmsDate,
            [SELECT Loan_Agreement_Date__c FROM Credit_Facility__c WHERE Id = :cf.Id].Loan_Agreement_Date__c,
            'Manual CF should get the LMS business date.');
        System.assertEquals(dmlAfterFirst, dmlAfterSecond, 'Second call on the same day must not update the CF.');
    }

    // LAPIC-4321: E-Sign CF - regenerating the agreement moves an older Loan_Agreement_Date__c to the latest LMS business date
    @IsTest
    static void testGetOpportunityESignSetsAgreementDate() {

        Credit_Facility__c cf = getTestFacility();
        Date oldDate = Date.today().addDays(-10);
        creditFacilityTriggerHandler.stopCfTrigger = true; // setup only: the full CF trigger here alone exceeds 100 SOQL
        update new Credit_Facility__c(Id = cf.Id, Signing_Method__c = 'E-Sign', Loan_Agreement_Date__c = oldDate);
        creditFacilityTriggerHandler.stopCfTrigger = false;
        Date lmsDate = [SELECT Current_Date__c FROM LMS_Business_Date__c LIMIT 1].Current_Date__c;

        Test.startTest();
        LAP_Generate_CreditFacility_Insurance.getOpportunity(String.valueOf(cf.Id));
        Test.stopTest();

        System.assertEquals(lmsDate,
            [SELECT Loan_Agreement_Date__c FROM Credit_Facility__c WHERE Id = :cf.Id].Loan_Agreement_Date__c,
            'E-Sign CF should get the latest LMS business date when the agreement is generated.');
    }

    // ── IsCongaEnabled = No: InstantDocs path ──
    // In isolated tests the InstantDocs package reports itself inactive, so InstantDocsCustomDocController
    // may reject the dispatch (or a data set may lack fixture data). That error is accepted; only errors
    // raised by our own template lookup fail the tests below.

    private static final String LOOKUP_ERROR_PREFIX = 'No active InstantDocs template';

    private static x360dc__Template__c newTemplate(String name, String objectApiName, String documentType, Boolean isActive) {
        return new x360dc__Template__c(
            Name                     = name,
            x360dc__SObject_Name__c  = objectApiName,
            x360dc__Document_Type__c = documentType,
            x360dc__IsActive__c      = isActive
        );
    }

    private static void insertLapTemplates() {
        List<x360dc__Template__c> templates = new List<x360dc__Template__c>{
            newTemplate(LAP_Generate_CreditFacility_Insurance.CF_AGREEMENT_TEMPLATE, 'Credit_Facility__c', 'PDF', true)
        };
        for (String templateName : LAP_Generate_CreditFacility_Insurance.INSURANCE_TEMPLATES.values()) {
            templates.add(newTemplate(templateName, 'Insurance__c', 'PDF', true));
        }
        insert templates;
    }

    /** Runs the call; returns the template name, or null when the InstantDocs controller rejected the dispatch. */
    private static String callAndAcceptDispatchRejection(Id recordId, String insurerName, Boolean isFacility) {
        try {
            return isFacility
                ? LAP_Generate_CreditFacility_Insurance.generateFacilityAgreementInstantDocs(recordId)
                : LAP_Generate_CreditFacility_Insurance.generateInsuranceFormInstantDocs(recordId, insurerName);
        } catch (AuraHandledException e) {
            System.assert(!String.valueOf(e.getMessage()).startsWith(LOOKUP_ERROR_PREFIX),
                'Template lookup must succeed: ' + e.getMessage());
            return null;
        }
    }

    @IsTest
    static void testInstantDocsInsurerMapping() {
        insertLapTemplates();
        Insurance__c insurance = getTestInsurance();
        Map<String, String> expected = new Map<String, String>{
            'HDFC Life'             => 'LAP_HDFCLife Insurance',
            'ICICI Lombard'         => 'LAP_IciciLombard Insurance',
            'ICICI PRUDENTIAL LIFE' => 'LAP_ICICIPru Insurance',
            'Kotak Life'            => 'LAP_KotakLifeInsurance'
        };

        Test.startTest();
        for (String insurer : expected.keySet()) {
            String templateName = LAP_Generate_CreditFacility_Insurance.INSURANCE_TEMPLATES.get(insurer.toLowerCase());
            System.assertEquals(expected.get(insurer), templateName, 'Template for ' + insurer);
            System.assertEquals(expected.get(insurer),
                LAP_Generate_CreditFacility_Insurance.findInstantDocsTemplate(templateName, 'Insurance__c').Name);
            String result = callAndAcceptDispatchRejection(insurance.Id, insurer, false);
            System.assert(result == null || result == expected.get(insurer), 'Returns the template name');
        }
        Test.stopTest();
    }

    @IsTest
    static void testInstantDocsFacilityTemplateOnCreditFacility() {
        insertLapTemplates();
        Credit_Facility__c cf = getTestFacility();

        Test.startTest();
        System.assertEquals('LAPCreditFacilityAgreement',
            LAP_Generate_CreditFacility_Insurance.findInstantDocsTemplate('LAPCreditFacilityAgreement', 'Credit_Facility__c').Name);
        String result = callAndAcceptDispatchRejection(cf.Id, null, true);
        Test.stopTest();

        System.assert(result == null || result == 'LAPCreditFacilityAgreement', 'Returns the template name');
    }

    @IsTest
    static void testInstantDocsTemplateNotFound() {
        // Inactive template and a template on the wrong object must not be picked
        insert new List<x360dc__Template__c>{
            newTemplate('LAP_HDFCLife Insurance', 'Insurance__c', 'PDF', false),
            newTemplate('LAPCreditFacilityAgreement', 'Opportunity', 'PDF', true)
        };
        Insurance__c insurance = getTestInsurance();
        Credit_Facility__c cf = getTestFacility();
        List<String> messages = new List<String>();

        Test.startTest();
        try {
            LAP_Generate_CreditFacility_Insurance.generateInsuranceFormInstantDocs(insurance.Id, 'HDFC Life');
        } catch (AuraHandledException e) {
            messages.add(e.getMessage());
        }
        try {
            LAP_Generate_CreditFacility_Insurance.generateFacilityAgreementInstantDocs(cf.Id);
        } catch (AuraHandledException e) {
            messages.add(e.getMessage());
        }
        Test.stopTest();

        System.assertEquals(2, messages.size(), 'Both calls must fail');
        for (String message : messages) {
            System.assert(message.startsWith(LOOKUP_ERROR_PREFIX), message);
        }
    }

    @IsTest
    static void testInstantDocsUnknownOrBlankInsurer() {
        Insurance__c insurance = getTestInsurance();
        List<String> messages = new List<String>();

        Test.startTest();
        for (String insurer : new List<String>{ 'Unknown Insurer', ' ' }) {
            try {
                LAP_Generate_CreditFacility_Insurance.generateInsuranceFormInstantDocs(insurance.Id, insurer);
            } catch (AuraHandledException e) {
                messages.add(e.getMessage());
            }
        }
        try {
            LAP_Generate_CreditFacility_Insurance.generateFacilityAgreementInstantDocs(null);
        } catch (AuraHandledException e) {
            messages.add(e.getMessage());
        }
        Test.stopTest();

        System.assertEquals(3, messages.size(), 'All three calls must fail');
        System.assert(messages[0].contains('Unknown Insurer'), messages[0]);
    }

    @IsTest
    static void testInstantDocsDocumentType() {
        Test.startTest();
        String pdf = LAP_Generate_CreditFacility_Insurance.resolveDocumentType(newTemplate('T1', 'Insurance__c', 'PDF', true));
        String fromAny = LAP_Generate_CreditFacility_Insurance.resolveDocumentType(newTemplate('T2', 'Insurance__c', 'Any', true));
        Boolean blankRejected = false;
        try {
            LAP_Generate_CreditFacility_Insurance.resolveDocumentType(newTemplate('T3', 'Insurance__c', null, true));
        } catch (AuraHandledException e) {
            blankRejected = e.getMessage().contains('no Document Type');
        }
        Test.stopTest();

        System.assertEquals('PDF', pdf);
        System.assertEquals('PDF', fromAny, 'Any is sent as PDF');
        System.assert(blankRejected, 'Blank document type must stop the generation');
    }

    @IsTest
    static void testInstantDocsManualSetsAgreementDate() {
        insertLapTemplates();
        Credit_Facility__c cf = getTestFacility();
        creditFacilityTriggerHandler.stopCfTrigger = true; // setup only: the full CF trigger here alone exceeds 100 SOQL
        update new Credit_Facility__c(Id = cf.Id, Signing_Method__c = 'Manual', Reason_to_switch_E_Sign_to_manual__c = 'Test reason', Loan_Agreement_Date__c = null);
        creditFacilityTriggerHandler.stopCfTrigger = false;
        Date lmsDate = [SELECT Current_Date__c FROM LMS_Business_Date__c LIMIT 1].Current_Date__c;

        Test.startTest();
        callAndAcceptDispatchRejection(cf.Id, null, true);
        Test.stopTest();

        System.assertEquals(lmsDate,
            [SELECT Loan_Agreement_Date__c FROM Credit_Facility__c WHERE Id = :cf.Id].Loan_Agreement_Date__c,
            'Manual CF gets the LMS business date on the InstantDocs path too.');
    }

    @IsTest
    static void testInstantDocsESignSetsAgreementDate() {
        insertLapTemplates();
        Credit_Facility__c cf = getTestFacility();
        Date oldDate = Date.today().addDays(-10);
        creditFacilityTriggerHandler.stopCfTrigger = true; // setup only: the full CF trigger here alone exceeds 100 SOQL
        update new Credit_Facility__c(Id = cf.Id, Signing_Method__c = 'E-Sign', Loan_Agreement_Date__c = oldDate);
        creditFacilityTriggerHandler.stopCfTrigger = false;
        Date lmsDate = [SELECT Current_Date__c FROM LMS_Business_Date__c LIMIT 1].Current_Date__c;

        Test.startTest();
        callAndAcceptDispatchRejection(cf.Id, null, true);
        Test.stopTest();

        System.assertEquals(lmsDate,
            [SELECT Loan_Agreement_Date__c FROM Credit_Facility__c WHERE Id = :cf.Id].Loan_Agreement_Date__c,
            'E-Sign CF gets the latest LMS business date on the InstantDocs path too.');
    }
}