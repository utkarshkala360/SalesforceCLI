// ═══════════════════════════════════════════════════════════════════════════════════════════════
// PATCH for InstantDocsCustomDocController (Yash's version, last modified 2026-11-28 18:10 UTC)
// Written in the class's own style (field maps + queryRows + getPathValue). NOT DEPLOYED.
//
// What it fixes on the eSign Loan Agreement (template v13), per Hero's observations:
//   * Name / Designation of the Person signing on behalf of the Borrower  -> rows now carry 'SNo' (template prints
//     "{SNo}. {Name}" like Conga's "{{ROW_NUMBER}}. NAME") and only ACTIVE signatories of the loan's PRIMARY
//     APPLICANT are sent (Conga TestAuthPrimary).
//   * Co-Borrower execution table / KFS "5. Details of the Co-Borrower/s"  -> new keys X360ID.coApplicants and
//     X360ID.coBorrower0..4 (Conga CoApp + C0..C4).
//   * KFS "4. Details of the Borrower" Address                           -> new key X360ID.borrowerAddress
//     (Address__c of the account's Preferred_Communication_Address__c type, Conga BorrowerAddr).
// Every key the class sends today is still sent under the same name; existing rows only gain extra keys.
// Conga's Product_Line__c = 'UBL' filter is intentionally NOT applied: this method serves every "loan agreement"
// template, and for a UBL loan the filter is always true anyway.
//
// HOW TO APPLY: (1) replace the three LOAN_KIT_*_FIELDS maps with the four below, (2) replace the whole
// loanKitWrapperMapping method with the one below, (3) add the small helper str() at the end.
// ═══════════════════════════════════════════════════════════════════════════════════════════════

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

        Map<String, Object> wrapper = new Map<String, Object>{
            'X360ID.authorizedSignatories'      => signatories,
            'X360ID.authorizedSignatoriesCount' => signatories.size(),
            'X360ID.guarantorCoApplicants'      => guarantors,
            'X360ID.guarantorCoApplicantsCount' => guarantors.size(),
            'X360ID.bankingSummary'             => bankingSummary,
            'X360ID.bankingSummaryCount'        => bankingSummary.size(),
            'X360ID.coApplicants'               => coApplicants,
            'X360ID.coApplicantsCount'          => coApplicants.size(),
            'X360ID.borrowerAddress'            => borrowerAddress
        };
        for (Integer s = 0; s < 5; s++) { wrapper.put('X360ID.coBorrower' + s, coBorrowerSlots[s]); }
        return JSON.serialize(wrapper);
    }

    /** Null-safe string for wrapper values (blank renders blank, never "null"). */
    private static String str(Object v) { return v == null ? '' : String.valueOf(v); }
