// ───────────────────────────────────────────────────────────────────────────────────────────────
// LoanKitWrapper v12 — PROPOSED replacement for InstantDocsCustomDocController.loanKitWrapperMapping
// NOT DEPLOYED (Hero org is read-only for Claude). Same signature as Yash's version of 2026-11-28 18:10 UTC.
//
// Why (Hero eSign Loan Agreement observations, [borrower co. A] LLP loan 189563 / facility a0VBg000005ipVNMAY):
//   * "Name/Designation of the Person signing on behalf of the Borrower is missing"
//       Yash's version sends X360ID.authorizedSignatories with Name + Designation but NO 'SNo' key and no Conga
//       filters. Template v12 prints "{SNo}. {Name}" (Conga: {{ROW_NUMBER}}. NAME). -> this adds SNo + filters
//       Is_Active__c, Parent_Primary_Applicant__c = loan's Primary Applicant, Product_Line__c = 'UBL' (TestAuthPrimary).
//   * Co-Borrower execution table blank / "5. Mapping is not done" (KFS 5. Details of the Co-Borrower/s)
//       Yash's version has no X360ID.coApplicants / X360ID.coBorrower0..4 / X360ID.borrowerAddress -> added.
//   Every key Yash already sends is still sent with the same names (authorizedSignatories, guarantorCoApplicants,
//   bankingSummary + counts), so other templates using them are unaffected; rows only gain extra keys.
//   Expected output for the [borrower co. A] loan: sample_wrapper_UBL-189563_EY.json (matches Conga's [borrower co. A] PDF).
// ───────────────────────────────────────────────────────────────────────────────────────────────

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
        Credit_Facility__c cf = facilities[0];
        Id oppId     = cf.Credit_Application__c;
        Id accountId = cf.Credit_Application__r?.AccountId;
        String prefAddrType = cf.Credit_Application__r?.Account?.Preferred_Communication_Address__c;

        List<Map<String, Object>> signatories    = new List<Map<String, Object>>();
        List<Map<String, Object>> coApplicants   = new List<Map<String, Object>>();
        List<Map<String, Object>> bankingSummary = new List<Map<String, Object>>();
        List<Map<String, Object>> borrowerAddr   = new List<Map<String, Object>>();
        List<List<Map<String, Object>>> slots    = new List<List<Map<String, Object>>>();
        for (Integer s = 0; s < 5; s++) { slots.add(new List<Map<String, Object>>()); }
        List<Map<String, Object>> guarantorsCompat = new List<Map<String, Object>>();   // Yash's existing key

        if (oppId != null) {
            // TestAuthPrimary: signatories of the loan's Primary Applicant (launcher passes primaryApp[0].Id)
            List<Primary_Applicant__c> primary = [
                SELECT Id FROM Primary_Applicant__c WHERE Loan_Application__c = :oppId WITH USER_MODE LIMIT 1
            ];
            if (!primary.isEmpty()) {
                Integer sn = 1;
                for (AuthorizedSignatory__c a : [
                    SELECT Name, Designation_of_Authorized_Signatory__c
                    FROM   AuthorizedSignatory__c
                    WHERE  Loan_Application__c = :oppId
                      AND  Loan_Application__r.Product_Line__c = 'UBL'
                      AND  Parent_Primary_Applicant__c = :primary[0].Id
                      AND  Is_Active__c = true
                    WITH USER_MODE
                    ORDER BY CreatedDate
                ]) {
                    signatories.add(new Map<String, Object>{
                        'SNo'                                    => sn++,
                        'Name'                                   => blank(a.Name),
                        'Designation_of_Authorized_Signatory__c' => blank(a.Designation_of_Authorized_Signatory__c)
                    });
                }
            }

            // CoApp (execution table + co-borrower names) and C0..C4 (KFS §5) from one query
            Integer n = 1, slot = 0;
            for (Guarantor_Co_Applicant__c g : [
                SELECT Type__c, RecordType.Name, Related_Auth_Name__c, Related_Auth_Designation__c,
                       Customer__r.Name, Customer__r.Organization_constitution__c,
                       Customer__r.PAN__c, Customer__r.Preferred_Communication__c
                FROM   Guarantor_Co_Applicant__c
                WHERE  Credit_Application__c = :oppId
                WITH USER_MODE
                ORDER BY CreatedDate
            ]) {
                String constitution = blank(g.Customer__r?.Organization_constitution__c);
                Boolean individual  = constitution == 'Individual';
                guarantorsCompat.add(new Map<String, Object>{ 'Organization_constitution__c' => constitution });

                if (g.Type__c == 'Co-Applicant') {                       // Conga [CoApp] query filter
                    coApplicants.add(new Map<String, Object>{
                        'SNo'             => n++,
                        'CustomerName'    => blank(g.Customer__r?.Name),
                        'Constitution'    => constitution,
                        'AuthName'        => individual ? 'NA' : blank(g.Related_Auth_Name__c),        // Conga IF = "Individual" "NA"
                        'AuthDesignation' => individual ? 'NA' : blank(g.Related_Auth_Designation__c)
                    });
                }
                if (g.RecordType?.Name == 'Co-Applicant' && slot < 5) {  // launcher: [C{i}] per Co-Applicant record type
                    slots[slot++].add(new Map<String, Object>{
                        'Constitution' => constitution,
                        'Name'         => blank(g.Customer__r?.Name),
                        'Address'      => blank(g.Customer__r?.Preferred_Communication__c),
                        'PAN'          => blank(g.Customer__r?.PAN__c)
                    });
                }
            }

            // BS: all banking summaries of the loan (Conga query has no filter/limit)
            for (Banking_Summary__c b : [
                SELECT BankACNo__c, BankName__c, Bank_Name__c, Account_Holder_Name__c
                FROM   Banking_Summary__c
                WHERE  Credit_Application__c = :oppId
                WITH USER_MODE
                ORDER BY CreatedDate
            ]) {
                bankingSummary.add(new Map<String, Object>{
                    'BankACNo__c'            => blank(b.BankACNo__c),
                    'BankName__c'            => blank(b.BankName__c),
                    'Bank_Name__c'           => blank(b.Bank_Name__c),
                    'Account_Holder_Name__c' => blank(b.Account_Holder_Name__c)
                });
            }

            // BorrowerAddr: only when a preferred communication address type is set (launcher condition)
            if (accountId != null && String.isNotBlank(prefAddrType)) {
                for (Address__c ad : [
                    SELECT Complete_Address__c FROM Address__c
                    WHERE  Customer__c = :accountId AND Address_Type__c = :prefAddrType
                    WITH USER_MODE
                    LIMIT 1
                ]) {
                    borrowerAddr.add(new Map<String, Object>{ 'Complete_Address__c' => blank(ad.Complete_Address__c) });
                }
            }
        }

        Map<String, Object> w = new Map<String, Object>{
            'X360ID.authorizedSignatories'      => signatories,
            'X360ID.authorizedSignatoriesCount' => signatories.size(),
            'X360ID.coApplicants'               => coApplicants,
            'X360ID.coApplicantsCount'          => coApplicants.size(),
            'X360ID.bankingSummary'             => bankingSummary,
            'X360ID.bankingSummaryCount'        => bankingSummary.size(),
            'X360ID.borrowerAddress'            => borrowerAddr,
            'X360ID.guarantorCoApplicants'      => guarantorsCompat,          // unchanged existing key
            'X360ID.guarantorCoApplicantsCount' => guarantorsCompat.size()
        };
        for (Integer s = 0; s < 5; s++) { w.put('X360ID.coBorrower' + s, slots[s]); }
        return JSON.serialize(w);
    }

    private static String blank(String v) { return v == null ? '' : v; }
