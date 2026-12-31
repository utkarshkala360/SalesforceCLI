/**
 * X360ID Apex data set for the LAP Credit Facility Agreement v6 -- 360 SmartDocs / InstantDocs.
 * Base record = Credit_Facility__c.
 *
 * Supplies what the template cannot reach with a parent lookup or a single child loop of the facility
 * (playbook rules 1 + 2), mirroring the Conga queries of LAPCreditFacilityAgreement_v6:
 *
 *   applicant        (1)    nameUpper, constitutionUpper, prefCommUpper           Conga LApp \* Upper (CMQ-0468)
 *   applicantSig     (1)    individual, proprietorship, publicLtd, privateLtd, llp, huf, trust, society
 *                           = Conga IF ACCOUNT_ORGANIZATION_CONSTITUTION = "<type>" "<name><Auths: NAME, >" ""
 *   auths            (n)    name, nameUpper, designation, designationUpper          CMQ-0393
 *   authlist         (n)    display  (IF PARENT_PRIMARY_APPLICANT = "" "" "NAME, ")  CMQ-0396
 *   coApps           (n)    rowNumber, name, nameUpper, constitutionUpper, signatoryNames,
 *                           signatoryDesignations                                   CMQ-0092 (+ Authorized_Signatories__r)
 *   coAppNames       (1)    list  (Conga TableList:CoApp:CUSTOMER_NAME:,)
 *   coApp0..coApp9   (0/1)  constitutionUpper, nameUpper, prefCommUpper, pan, name, prefComm,
 *                           fatherSpouse, motherMaiden, email, mobile               CMQ-0180, n-th co-applicant
 *   guarantor0..5    (0/1)  same keys (pan = PAN__c)                                CMQ-0180, n-th guarantor
 *   coApp<n>Na / guarantor<n>Na (1 row only when slot n is empty)  = Conga IF RowCount:Cn > "0" "" "NA block"
 *   guarantors       (n)    rowNumber, name, listOfAssets, constitution, authSignatoryName,
 *                           authSignatoryDesignation                                CMQ-0091
 *   guarantorAssets  (0/1)  present  (1 row when any guarantor has a list of assets)
 *   bankingSummary   (n)    emiDueDate                                              CMQ-0093
 *   repaymentDetails (0/1)  totalTenureWithPemi, installmentStartDate (dd-MM-yyyy)  CMQ-0381
 *   pemiCharge       (0/1)  effectiveAmount                                         CMQ-0389
 *   rocTotal         (1)    value = ROC MCA + ROC Vendor Effective_Amount, ###0     Conga formula (decision D3)
 *   securityPrimary / securityColl (n)  name, mortgageType, collateralAddress, city, state, pinCode,
 *                           ownerName, otherOwners                                  CMQ-0395 / CMQ-0394
 *   chargesShort     (n)    rowNumber, name, shortReceiveds                         CMQ-0457
 *   chargesTotal     (1)    total  SUM(Short_Receiveds__c)                          CMQ-0467
 *   paymentDetails   (n)    rowNumber, accountHolderName, accountNumber, bankName, paymentMode, splitAmount  CMQ-0465
 *   paymentTotal     (1)    total  SUM(Split_Amount__c)                             CMQ-0466
 *
 * Queries are dynamic and drop any field that does not exist in the org (see skippedFields), so the class
 * compiles and runs even if a field is removed.
 *
 * Wrapper contract: same as InstantDocsCustomDocController (the class that serves X360ID.* data sets in this
 * org; there is no separate interface). getWrapperJson returns ONE JSON object whose top-level keys are
 * 'X360ID.<key>' (list of row maps) plus 'X360ID.<key>Count' (Integer). Blank display values are 'NA';
 * signature-table values stay ''. Amounts printed with Rs. and /- send no row when blank.
 * Called by InstantDocsCustomDocController for templates whose name contains 'lap' and 'facility agreement'.
 */
public with sharing class LAPCreditFacilityAgreementDataSet {

    private static final String WRAPPER_PREFIX = 'X360ID.';
    private static final String DASH_DATE_FMT = 'dd-MM-yyyy';     // Conga \@ "dd-MM-yyyy"
    private static final Integer CO_APP_SLOTS = 10;               // Conga C0..C9
    private static final Integer GUARANTOR_SLOTS = 6;             // Conga G0..G5
    /** Co-applicant signatories share one table cell; Conga printed one paragraph per signatory. */
    @TestVisible private static final String SIGNATORY_SEPARATOR = ', ';
    @TestVisible private static List<String> skippedFields = new List<String>();

    /** Conga constitution literal -> applicantSig key (compared case-sensitively, like Word's IF). */
    private static final Map<String, String> CONSTITUTION_KEYS = new Map<String, String>{
        'Individual' => 'individual', 'Proprietorship' => 'proprietorship', 'Public Limited' => 'publicLtd',
        'Private Limited' => 'privateLtd', 'Limited Liability Partnership' => 'llp',
        'Hindu Undivided Family' => 'huf', 'Trust' => 'trust', 'Society' => 'society'
    };
    /** Leading text inside the Conga IF true-branch, kept as Conga printed it. */
    private static final Map<String, String> CONSTITUTION_PREFIX = new Map<String, String>{ 'society' => '   ' };

    private static final List<String> CF_FIELDS = new List<String>{
        'Id', 'Credit_Application__c',
        'Credit_Application__r.Account.Name_for_sanction_letter__c',
        'Credit_Application__r.Account.Organization_constitution__c',
        'Credit_Application__r.Account.Preferred_Communication__c'
    };
    private static final List<String> PARTY_FIELDS = new List<String>{
        'Id', 'Name', 'Type__c', 'List_of_Assets__c', 'Customer__c',
        'Customer__r.Name', 'Customer__r.Name_for_sanction_letter__c', 'Customer__r.Organization_constitution__c',
        'Customer__r.Preferred_Communication__c', 'Customer__r.PAN__c', 'Customer__r.PAN__pc',
        'Customer__r.FathersSpouseName__c', 'Customer__r.Mother_Maiden_Name__c',
        'Customer__r.Email_for_sanction_letter__c', 'Customer__r.Mobile_For_Sanction_Letter__c',
        'Customer__r.Name_of_Authorized_Signatory__c', 'Customer__r.Disgnation_of_Authorized_Signatory__c'
    };
    private static final List<String> SECURITY_FIELDS = new List<String>{
        'Id', 'Securities__r.Name', 'Securities__r.Mortgage_Type__c', 'Securities__r.Collateral_address__c',
        'Securities__r.City__c', 'Securities__r.State__c', 'Securities__r.Pin_Code__c',
        'Securities__r.Owner_name__c', 'Securities__r.Other_Property_Owners__c'
    };

    // ------------------------------------------------------------------------------------------
    /**
     * @description Wrapper JSON for a Credit Facility, in the InstantDocsCustomDocController format:
     *              {"X360ID.coApps": [...], "X360ID.coAppsCount": 2, ...}
     */
    public static String getWrapperJson(Id creditFacilityId) {
        Map<String, Object> wrapper = new Map<String, Object>();
        Map<String, Object> data = getData(creditFacilityId);
        for (String key : data.keySet()) {
            Object rows = data.get(key);
            wrapper.put(WRAPPER_PREFIX + key, rows);
            if (rows instanceof List<Object>) wrapper.put(WRAPPER_PREFIX + key + 'Count', ((List<Object>) rows).size());
        }
        return JSON.serialize(wrapper);
    }

    /** Data sets keyed without the X360ID. prefix (used by getWrapperJson and the test). */
    public static Map<String, Object> getData(Id creditFacilityId) {
        Map<String, Object> out = new Map<String, Object>();
        Map<String, Object> cfBind = new Map<String, Object>{ 'p0' => creditFacilityId };

        List<SObject> cfs = query('Credit_Facility__c', CF_FIELDS, 'Id = :p0', cfBind, null);
        SObject cf = cfs.isEmpty() ? null : cfs[0];
        Id oppId = cf == null ? null : (Id) val(cf, 'Credit_Application__c');
        Map<String, Object> oppBind = new Map<String, Object>{ 'p0' => oppId };

        // Applicant (Opportunity.Account) and its signatories
        List<SObject> auths = query('AuthorizedSignatory__c',
            new List<String>{ 'Id', 'Name', 'Designation_of_Authorized_Signatory__c' },
            'Loan_Application__c = :p0 AND Parent_Primary_Applicant__c != null AND Is_Active__c = true AND Signed_on_Loan_Docs__c = \'Yes\'',
            oppBind, 'ORDER BY CreatedDate, Id');
        out.put('applicant', new List<Object>{ buildApplicant(cf) });
        out.put('applicantSig', new List<Object>{ buildApplicantSig(cf, auths) });
        out.put('auths', buildAuths(auths));
        out.put('authlist', buildAuthlist(query('AuthorizedSignatory__c',
            new List<String>{ 'Id', 'Name', 'Parent_Primary_Applicant__c' },
            'Loan_Application__c = :p0 AND RecordType.Name != \'Primary Applicant\' AND Is_Active__c = true',
            oppBind, 'ORDER BY CreatedDate, Id')));

        // Co-applicants and guarantors (children of the Opportunity)
        List<SObject> coApps = query('Guarantor_Co_Applicant__c', PARTY_FIELDS,
            'Credit_Application__c = :p0 AND Type__c = \'Co-Applicant\'', oppBind, 'ORDER BY CreatedDate, Id');
        List<SObject> guarantors = query('Guarantor_Co_Applicant__c', PARTY_FIELDS,
            'Credit_Application__c = :p0 AND RecordType.Name = \'Guarantor\'', oppBind, 'ORDER BY CreatedDate, Id');
        Set<Id> coAppIds = new Set<Id>();
        for (SObject r : coApps) coAppIds.add(r.Id);
        List<SObject> coSigs = query('AuthorizedSignatory__c',
            new List<String>{ 'Id', 'Name', 'Designation_of_Authorized_Signatory__c', 'Parent_Guarantor_Co_Applicant__c' },
            'Parent_Guarantor_Co_Applicant__c IN :p0 AND Is_Active__c = true AND Signed_on_Loan_Docs__c = \'Yes\'',
            new Map<String, Object>{ 'p0' => coAppIds.isEmpty() ? null : coAppIds }, 'ORDER BY CreatedDate, Id');
        out.put('coApps', buildCoApps(coApps, coSigs));
        out.put('coAppNames', new List<Object>{ new Map<String, Object>{ 'list' => coAppNameList(coApps) } });
        putSlots(out, 'coApp', coApps, CO_APP_SLOTS, 'Customer__r.PAN__pc');
        putSlots(out, 'guarantor', guarantors, GUARANTOR_SLOTS, 'Customer__r.PAN__c');
        out.put('guarantors', buildGuarantors(guarantors));
        out.put('guarantorAssets', buildGuarantorAssets(guarantors));
        out.put('bankingSummary', buildBankingSummary(query('Banking_Summary__c',
            new List<String>{ 'Id', 'EMI_Due_Date__c' }, 'Credit_Application__c = :p0', oppBind, 'ORDER BY CreatedDate, Id')));

        // Children / aggregates of the facility
        out.put('repaymentDetails', buildRepaymentDetails(query('Repayment_Details__c',
            new List<String>{ 'Id', 'UBL_Total_Loan_Tenure_with_PEMI__c', 'Installment_Start_Date__c' },
            'Credit_Facility__c = :p0', cfBind, 'ORDER BY CreatedDate DESC LIMIT 1')));
        out.put('pemiCharge', buildPemi(query('Charge__c', new List<String>{ 'Id', 'Effective_Amount__c' },
            'Credit_Facility__c = :p0 AND Name = \'PEMI\'', cfBind, 'LIMIT 1')));
        out.put('rocTotal', oneRow('value', (String) buildRocTotal(query('Charge__c', new List<String>{ 'Id', 'Name', 'Effective_Amount__c' },
            'Credit_Facility__c = :p0 AND Name IN (\'ROC MCA Fees_Corp\', \'ROC Vendor Fee_Corp\')', cfBind, null)).get('value')));
        out.put('securityPrimary', buildSecurities(query('Security__c', SECURITY_FIELDS,
            'Credit_Facility__c = :p0 AND Security_Type__c = \'Main\'', cfBind, 'ORDER BY CreatedDate, Id')));
        out.put('securityColl', buildSecurities(query('Security__c', SECURITY_FIELDS,
            'Credit_Facility__c = :p0 AND Security_Type__c IN (\'Additional\', \'Interim\', \'Negative Lien\')', cfBind, 'ORDER BY CreatedDate, Id')));
        out.put('chargesShort', buildChargesShort(query('Charge__c', new List<String>{ 'Id', 'Name', 'Short_Receiveds__c' },
            'Credit_Facility__c = :p0 AND Short_Received__c != 0', cfBind, 'ORDER BY CreatedDate, Id')));
        out.put('chargesTotal', oneRow('total',
            sumOf('Charge__c', 'Short_Receiveds__c', 'Credit_Facility__c = :p0', cfBind)));
        out.put('paymentDetails', buildPayments(query('Payment_Details__c',
            new List<String>{ 'Id', 'Account_Holder_Name__c', 'Payment_Mode__c', 'Account_Number__c', 'Split_Amount__c', 'Bank_Name__c' },
            'Disbursement__r.Credit_Facility__c = :p0', cfBind, 'ORDER BY CreatedDate, Id')));
        out.put('paymentTotal', new List<Object>{ new Map<String, Object>{
            'total' => na(sumOf('Payment_Details__c', 'Split_Amount__c', 'Disbursement__r.Credit_Facility__c = :p0', cfBind)) } });

        if (!skippedFields.isEmpty()) System.debug(LoggingLevel.WARN, 'LAPCreditFacilityAgreementDataSet skipped: ' + skippedFields);
        return out;
    }

    // ------------------------------------------------------------------------------------------ builders
    @TestVisible
    private static Map<String, Object> buildApplicant(SObject cf) {
        return new Map<String, Object>{
            'nameUpper'         => na(up(str(cf, 'Credit_Application__r.Account.Name_for_sanction_letter__c'))),
            'constitutionUpper' => na(up(str(cf, 'Credit_Application__r.Account.Organization_constitution__c'))),
            'prefCommUpper'     => na(up(str(cf, 'Credit_Application__r.Account.Preferred_Communication__c')))
        };
    }

    /** Conga: IF constitution = "<type>" "{{FIRST}} {{MIDDLE}} {{LAST}}{{Auths}}{{NAME}}, {{/Auths}}" "" (D1: name = Name_for_sanction_letter__c). */
    @TestVisible
    private static Map<String, Object> buildApplicantSig(SObject cf, List<SObject> auths) {
        String constitution = str(cf, 'Credit_Application__r.Account.Organization_constitution__c');
        String text = str(cf, 'Credit_Application__r.Account.Name_for_sanction_letter__c');
        for (SObject a : auths) text += str(a, 'Name') + ', ';
        Map<String, Object> m = new Map<String, Object>();
        for (String literal : CONSTITUTION_KEYS.keySet()) {
            String key = CONSTITUTION_KEYS.get(literal);
            String prefix = CONSTITUTION_PREFIX.containsKey(key) ? CONSTITUTION_PREFIX.get(key) : '';
            m.put(key, literal.equals(constitution) ? prefix + text : '');
        }
        return m;
    }

    @TestVisible
    private static List<Object> buildAuths(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        for (SObject r : recs) {
            rows.add(new Map<String, Object>{
                'name' => str(r, 'Name'), 'nameUpper' => up(str(r, 'Name')),
                'designation' => str(r, 'Designation_of_Authorized_Signatory__c'),
                'designationUpper' => up(str(r, 'Designation_of_Authorized_Signatory__c'))
            });
        }
        return rows;
    }

    @TestVisible
    private static List<Object> buildAuthlist(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        for (SObject r : recs) {
            rows.add(new Map<String, Object>{
                'display' => String.isBlank(str(r, 'Parent_Primary_Applicant__c')) ? '' : str(r, 'Name') + ', '
            });
        }
        return rows;
    }

    @TestVisible
    private static List<Object> buildCoApps(List<SObject> recs, List<SObject> sigs) {
        Map<Id, List<String>> names = new Map<Id, List<String>>();
        Map<Id, List<String>> desigs = new Map<Id, List<String>>();
        for (SObject s : sigs) {
            Id p = (Id) val(s, 'Parent_Guarantor_Co_Applicant__c');
            if (p == null) continue;
            if (!names.containsKey(p)) { names.put(p, new List<String>()); desigs.put(p, new List<String>()); }
            names.get(p).add(str(s, 'Name'));
            desigs.get(p).add(str(s, 'Designation_of_Authorized_Signatory__c'));
        }
        List<Object> rows = new List<Object>();
        Integer n = 1;
        for (SObject r : recs) {
            rows.add(new Map<String, Object>{
                'rowNumber' => n++,
                'name' => partyName(r),
                'nameUpper' => up(partyName(r)),
                'constitutionUpper' => up(str(r, 'Customer__r.Organization_constitution__c')),
                'signatoryNames' => names.containsKey(r.Id) ? String.join(names.get(r.Id), SIGNATORY_SEPARATOR) : '',
                'signatoryDesignations' => desigs.containsKey(r.Id) ? String.join(desigs.get(r.Id), SIGNATORY_SEPARATOR) : ''
            });
        }
        return rows;
    }

    @TestVisible
    private static String coAppNameList(List<SObject> recs) {
        List<String> names = new List<String>();
        for (SObject r : recs) names.add(partyName(r));
        return String.join(names, ',');
    }

    /** Positional slots (Conga aliases C0..C9 / G0..G5) plus the "slot is empty" companion keys. */
    @TestVisible
    private static void putSlots(Map<String, Object> out, String prefix, List<SObject> recs, Integer slots, String panPath) {
        for (Integer i = 0; i < slots; i++) {
            List<Object> slot = new List<Object>();
            List<Object> empty = new List<Object>();
            if (i < recs.size()) {
                SObject r = recs[i];
                slot.add(new Map<String, Object>{
                    'constitutionUpper' => na(up(str(r, 'Customer__r.Organization_constitution__c'))),
                    'nameUpper' => na(up(partyName(r))),
                    'prefCommUpper' => na(up(str(r, 'Customer__r.Preferred_Communication__c'))),
                    'pan' => na(str(r, panPath)),
                    'name' => na(partyName(r)),
                    'prefComm' => na(str(r, 'Customer__r.Preferred_Communication__c')),
                    'fatherSpouse' => na(str(r, 'Customer__r.FathersSpouseName__c')),
                    'motherMaiden' => na(str(r, 'Customer__r.Mother_Maiden_Name__c')),
                    'email' => na(str(r, 'Customer__r.Email_for_sanction_letter__c')),
                    'mobile' => na(str(r, 'Customer__r.Mobile_For_Sanction_Letter__c'))
                });
            } else {
                empty.add(new Map<String, Object>{ 'empty' => true });
            }
            out.put(prefix + i, slot);
            out.put(prefix + i + 'Na', empty);
        }
    }

    @TestVisible
    private static List<Object> buildGuarantors(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        Integer n = 1;
        for (SObject r : recs) {
            rows.add(new Map<String, Object>{
                'rowNumber' => n++,
                'name' => str(r, 'Name'),   // Conga GUARANTOR_CO_APPLICANT_NAME = record Name (reproduced)
                'listOfAssets' => str(r, 'List_of_Assets__c'),
                'constitution' => str(r, 'Customer__r.Organization_constitution__c'),
                'authSignatoryName' => str(r, 'Customer__r.Name_of_Authorized_Signatory__c'),
                'authSignatoryDesignation' => str(r, 'Customer__r.Disgnation_of_Authorized_Signatory__c')
            });
        }
        return rows;
    }

    /** One row when any guarantor has a list of assets: the template prints INR and /- only then, otherwise NA. */
    @TestVisible
    private static List<Object> buildGuarantorAssets(List<SObject> recs) {
        for (SObject r : recs) {
            if (String.isNotBlank(str(r, 'List_of_Assets__c'))) return oneRow('present', 'true');
        }
        return new List<Object>();
    }

    @TestVisible
    private static List<Object> buildBankingSummary(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        for (SObject r : recs) rows.addAll(oneRow('emiDueDate', str(r, 'EMI_Due_Date__c')));
        return rows;
    }

    @TestVisible
    private static List<Object> buildRepaymentDetails(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        for (SObject r : recs) {
            rows.add(new Map<String, Object>{
                'totalTenureWithPemi' => na(num(val(r, 'UBL_Total_Loan_Tenure_with_PEMI__c'))),
                'installmentStartDate' => na(dateStr(val(r, 'Installment_Start_Date__c'), DASH_DATE_FMT))
            });
        }
        if (rows.isEmpty()) {
            rows.add(new Map<String, Object>{ 'totalTenureWithPemi' => 'NA', 'installmentStartDate' => 'NA' });
        }
        return rows;
    }

    @TestVisible
    private static List<Object> buildPemi(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        for (SObject r : recs) rows.addAll(oneRow('effectiveAmount', num(val(r, 'Effective_Amount__c'))));
        return rows;
    }

    /** Conga: ={ROCMCA amount}+{ROCVendor amount} \# "###0"  (decision D3: computed, not the Word syntax error). */
    @TestVisible
    private static Map<String, Object> buildRocTotal(List<SObject> recs) {
        if (recs.isEmpty()) return new Map<String, Object>{ 'value' => '' };
        Decimal total = 0;
        for (SObject r : recs) {
            Object o = val(r, 'Effective_Amount__c');
            if (o != null) total += toDecimal(o);
        }
        return new Map<String, Object>{ 'value' => total.setScale(0, RoundingMode.HALF_UP).toPlainString() };
    }

    @TestVisible
    private static List<Object> buildSecurities(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        for (SObject r : recs) {
            // Address parts and owners each print as one value: one NA when all their parts are blank
            String address = str(r, 'Securities__r.Collateral_address__c');
            Boolean hasAddress = String.isNotBlank(address + str(r, 'Securities__r.City__c')
                + str(r, 'Securities__r.State__c') + str(r, 'Securities__r.Pin_Code__c'));
            String owner = str(r, 'Securities__r.Owner_name__c');
            Boolean hasOwner = String.isNotBlank(owner + str(r, 'Securities__r.Other_Property_Owners__c'));
            rows.add(new Map<String, Object>{
                'name' => na(str(r, 'Securities__r.Name')),
                'mortgageType' => na(str(r, 'Securities__r.Mortgage_Type__c')),
                'collateralAddress' => hasAddress ? address : 'NA',
                'city' => str(r, 'Securities__r.City__c'),
                'state' => str(r, 'Securities__r.State__c'),
                'pinCode' => str(r, 'Securities__r.Pin_Code__c'),
                'ownerName' => hasOwner ? owner : 'NA',
                'otherOwners' => str(r, 'Securities__r.Other_Property_Owners__c')
            });
        }
        return rows;
    }

    @TestVisible
    private static List<Object> buildChargesShort(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        Integer n = 1;
        for (SObject r : recs) {
            rows.add(new Map<String, Object>{
                'rowNumber' => n++, 'name' => str(r, 'Name'), 'shortReceiveds' => num(val(r, 'Short_Receiveds__c'))
            });
        }
        return rows;
    }

    @TestVisible
    private static List<Object> buildPayments(List<SObject> recs) {
        List<Object> rows = new List<Object>();
        Integer n = 1;
        for (SObject r : recs) {
            rows.add(new Map<String, Object>{
                'rowNumber' => n++,
                'accountHolderName' => na(str(r, 'Account_Holder_Name__c')),
                'accountNumber' => na(str(r, 'Account_Number__c')),
                'bankName' => na(str(r, 'Bank_Name__c')),
                'paymentMode' => na(str(r, 'Payment_Mode__c')),
                'splitAmount' => na(num(val(r, 'Split_Amount__c')))
            });
        }
        return rows;
    }

    // ------------------------------------------------------------------------------------------ helpers
    /** 'NA' when blank, otherwise the value unchanged. */
    @TestVisible
    private static String na(String s) { return String.isBlank(s) ? 'NA' : s; }

    /** One row holding the value, or no row when it is blank (the template then prints NA without its units). */
    @TestVisible
    private static List<Object> oneRow(String key, String value) {
        return String.isBlank(value) ? new List<Object>() : new List<Object>{ new Map<String, Object>{ key => value } };
    }

    /** Party display name: Name_for_sanction_letter__c (playbook rule 3), falling back to Customer__r.Name (what Conga printed). */
    @TestVisible
    private static String partyName(SObject r) {
        String n = str(r, 'Customer__r.Name_for_sanction_letter__c');
        return String.isNotBlank(n) ? n : str(r, 'Customer__r.Name');
    }

    /** Dynamic SOQL that keeps only fields existing in this org. :p0 binds the given value; null bind -> no rows. */
    @TestVisible
    private static List<SObject> query(String obj, List<String> fields, String whereClause, Map<String, Object> binds, String tail) {
        List<String> ok = new List<String>();
        for (String f : fields) {
            if (fieldExists(obj, f)) ok.add(f); else skippedFields.add(obj + '.' + f);
        }
        if (binds == null || binds.get('p0') == null || ok.isEmpty()) return new List<SObject>();
        String soql = 'SELECT ' + String.join(ok, ', ') + ' FROM ' + obj + ' WHERE ' + whereClause + (tail == null ? '' : ' ' + tail);
        try {
            return Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
        } catch (Exception e) {
            // A filter field missing in the org (or no access): the data set stays empty instead of failing the document.
            skippedFields.add(obj + ' query failed: ' + e.getMessage());
            return new List<SObject>();
        }
    }

    @TestVisible
    private static String sumOf(String obj, String field, String whereClause, Map<String, Object> binds) {
        if (!fieldExists(obj, field) || binds == null || binds.get('p0') == null) return '';
        try {
            List<AggregateResult> res = (List<AggregateResult>) Database.queryWithBinds(
                'SELECT SUM(' + field + ') total FROM ' + obj + ' WHERE ' + whereClause, binds, AccessLevel.USER_MODE);
            return res.isEmpty() ? '' : num(res[0].get('total'));
        } catch (Exception e) {
            skippedFields.add(obj + ' sum failed: ' + e.getMessage());
            return '';
        }
    }

    @TestVisible
    private static Boolean fieldExists(String obj, String path) {
        Schema.SObjectType t = Schema.getGlobalDescribe().get(obj);
        if (t == null) return false;
        List<String> parts = path.split('\\.');
        for (Integer i = 0; i < parts.size(); i++) {
            Map<String, Schema.SObjectField> fm = t.getDescribe().fields.getMap();
            if (i == parts.size() - 1) return fm.containsKey(parts[i].toLowerCase());
            Schema.SObjectType next = null;
            for (Schema.SObjectField sf : fm.values()) {
                Schema.DescribeFieldResult dr = sf.getDescribe();
                if (dr.getRelationshipName() != null && dr.getRelationshipName().equalsIgnoreCase(parts[i]) && !dr.getReferenceTo().isEmpty()) {
                    next = dr.getReferenceTo()[0];
                    break;
                }
            }
            if (next == null) return false;
            t = next;
        }
        return false;
    }

    @TestVisible
    private static Object val(SObject r, String path) {
        if (r == null) return null;
        List<String> parts = path.split('\\.');
        SObject cur = r;
        for (Integer i = 0; i < parts.size() - 1; i++) {
            try { cur = cur.getSObject(parts[i]); } catch (Exception e) { return null; }
            if (cur == null) return null;
        }
        try { return cur.get(parts[parts.size() - 1]); } catch (Exception e) { return null; }
    }

    @TestVisible
    private static String str(SObject r, String path) {
        Object o = val(r, path);
        return o == null ? '' : String.valueOf(o);
    }

    @TestVisible
    private static String up(String s) { return s == null ? '' : s.toUpperCase(); }

    @TestVisible
    private static String dateStr(Object o, String fmt) {
        if (o instanceof Date) {
            Date d = (Date) o;
            return Datetime.newInstance(d.year(), d.month(), d.day()).format(fmt);
        }
        if (o instanceof Datetime) return ((Datetime) o).format(fmt);
        return o == null ? '' : String.valueOf(o);
    }

    /** Numbers as Conga printed raw values: whole numbers without decimals, otherwise 2 decimals. */
    @TestVisible
    private static String num(Object o) {
        if (o == null) return '';
        if (!(o instanceof Decimal) && !(o instanceof Double) && !(o instanceof Integer) && !(o instanceof Long)) return String.valueOf(o);
        Decimal d = toDecimal(o);
        return d.setScale(0, RoundingMode.DOWN) == d ? d.setScale(0).toPlainString() : d.setScale(2, RoundingMode.HALF_UP).toPlainString();
    }

    private static Decimal toDecimal(Object o) {
        if (o instanceof Decimal) return (Decimal) o;
        return Decimal.valueOf(String.valueOf(o));
    }
}