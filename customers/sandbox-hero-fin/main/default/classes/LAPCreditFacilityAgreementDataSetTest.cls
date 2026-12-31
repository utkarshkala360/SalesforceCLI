/**
 * Tests for LAPCreditFacilityAgreementDataSet.
 * No DML: rows are built as in-memory SObjects via JSON deserialisation (this also sets formula /
 * read-only fields such as Name_for_sanction_letter__c and Short_Receiveds__c), and the live queries
 * are exercised with a well-formed Credit_Facility__c Id that has no record.
 */
@IsTest
private class LAPCreditFacilityAgreementDataSetTest {

    private static Id fakeId(Schema.SObjectType t, Integer n) {
        String s = String.valueOf(n);
        return Id.valueOf(t.getDescribe().getKeyPrefix() + '000000000000'.left(12 - s.length()) + s);
    }

    /** In-memory SObject of any type; nested Maps become parent relationships (e.g. 'Customer__r'). */
    private static SObject rec(String sobjectType, Map<String, Object> fields) {
        return (SObject) JSON.deserialize(JSON.serialize(withType(sobjectType, fields)), Type.forName(sobjectType));
    }

    private static Map<String, Object> withType(String sobjectType, Map<String, Object> fields) {
        Map<String, Object> m = new Map<String, Object>(fields);
        m.put('attributes', new Map<String, Object>{ 'type' => sobjectType });
        return m;
    }

    private static Map<String, Object> account(String sanctionName, String name, String constitution) {
        return withType('Account', new Map<String, Object>{
            'Name' => name,
            'Name_for_sanction_letter__c' => sanctionName,
            'Organization_constitution__c' => constitution,
            'Preferred_Communication__c' => 'Flat 1, Delhi',
            'PAN__c' => 'AAAPA1111A',
            'FathersSpouseName__c' => 'Father',
            'Mother_Maiden_Name__c' => 'Mother',
            'Email_for_sanction_letter__c' => 'a@example.com',
            'Mobile_For_Sanction_Letter__c' => '9999999999',
            'Name_of_Authorized_Signatory__c' => 'Signer'
        });
    }

    private static SObject party(Integer n, Map<String, Object> customer) {
        return rec('Guarantor_Co_Applicant__c', new Map<String, Object>{
            'Id' => fakeId(Guarantor_Co_Applicant__c.SObjectType, n),
            'Name' => 'GC-' + n,
            'List_of_Assets__c' => 'House',
            'Customer__r' => customer
        });
    }

    private static Map<String, Object> firstRow(Map<String, Object> data, String key) {
        return (Map<String, Object>) ((List<Object>) data.get(key))[0];
    }

    @IsTest
    static void blankValuesPrintNa() {
        SObject blankParty = rec('Guarantor_Co_Applicant__c', new Map<String, Object>{ 'Name' => 'GC-9' });
        Map<String, Object> out = new Map<String, Object>();
        LAPCreditFacilityAgreementDataSet.putSlots(out, 'guarantor', new List<SObject>{ blankParty }, 1, 'Customer__r.PAN__c');
        Map<String, Object> slot = firstRow(out, 'guarantor0');
        for (String key : slot.keySet()) System.assertEquals('NA', slot.get(key), key);

        Map<String, Object> sec = (Map<String, Object>) LAPCreditFacilityAgreementDataSet.buildSecurities(
            new List<SObject>{ rec('Security__c', new Map<String, Object>()) })[0];
        System.assertEquals('NA', sec.get('collateralAddress'), 'one NA for the whole address');
        System.assertEquals('', sec.get('city'));
        System.assertEquals('NA', sec.get('ownerName'), 'one NA for both owner fields');
        System.assertEquals('', sec.get('otherOwners'));

        Map<String, Object> pay = (Map<String, Object>) LAPCreditFacilityAgreementDataSet.buildPayments(
            new List<SObject>{ rec('Payment_Details__c', new Map<String, Object>()) })[0];
        System.assertEquals('NA', pay.get('bankName'));
        System.assertEquals('NA', pay.get('splitAmount'));

        System.assertEquals(0, LAPCreditFacilityAgreementDataSet.buildPemi(
            new List<SObject>{ rec('Charge__c', new Map<String, Object>{ 'Name' => 'PEMI' }) }).size());
        System.assertEquals(0, LAPCreditFacilityAgreementDataSet.buildGuarantorAssets(new List<SObject>{ blankParty }).size());
        System.assertEquals(1, LAPCreditFacilityAgreementDataSet.buildGuarantorAssets(
            new List<SObject>{ blankParty, party(1, account('Asha Rao', 'Asha', 'Individual')) }).size());
        System.assertEquals('0', LAPCreditFacilityAgreementDataSet.na('0'), 'zero is a value');
    }

    @IsTest
    static void getWrapperJsonWithoutRecordReturnsAllKeys() {
        Test.startTest();
        String json = LAPCreditFacilityAgreementDataSet.getWrapperJson(fakeId(Credit_Facility__c.SObjectType, 1));
        Test.stopTest();
        Map<String, Object> m = (Map<String, Object>) System.JSON.deserializeUntyped(json);
        for (String key : new List<String>{ 'applicant', 'applicantSig', 'auths', 'authlist', 'coApps', 'coAppNames',
                                            'coApp0', 'coApp9', 'coApp0Na', 'coApp9Na', 'guarantor0', 'guarantor5',
                                            'guarantor0Na', 'guarantor5Na', 'guarantors', 'guarantorAssets', 'bankingSummary',
                                            'repaymentDetails', 'pemiCharge', 'rocTotal', 'securityPrimary',
                                            'securityColl', 'chargesShort', 'chargesTotal', 'paymentDetails',
                                            'paymentTotal' }) {
            System.assert(m.containsKey('X360ID.' + key), 'missing key ' + key);
            System.assert(m.containsKey('X360ID.' + key + 'Count'), 'missing count ' + key);
        }
        System.assertEquals(1, (Integer) m.get('X360ID.coApp0NaCount'), 'empty slot gives the NA row');
        System.assertEquals(0, (Integer) m.get('X360ID.coApp0Count'));
        System.assertEquals(0, (Integer) m.get('X360ID.chargesShortCount'));
        for (String key : new List<String>{ 'rocTotal', 'chargesTotal', 'pemiCharge', 'guarantorAssets' }) {
            System.assertEquals(0, (Integer) m.get('X360ID.' + key + 'Count'), 'no row when blank: ' + key);
        }
        System.assertEquals('NA', firstRow(m, 'X360ID.applicant').get('nameUpper'));
        System.assertEquals('NA', firstRow(m, 'X360ID.repaymentDetails').get('installmentStartDate'));
        System.assertEquals('NA', firstRow(m, 'X360ID.paymentTotal').get('total'));
    }

    @IsTest
    static void applicantAndConstitutionBlocks() {
        SObject cf = rec('Credit_Facility__c', new Map<String, Object>{
            'Credit_Application__r' => withType('Opportunity', new Map<String, Object>{
                'Account' => account('Ravi Kumar', 'Ravi', 'Individual') }) });
        SObject s1 = rec('AuthorizedSignatory__c', new Map<String, Object>{
            'Name' => 'Sig One', 'Designation_of_Authorized_Signatory__c' => 'Director' });

        Map<String, Object> app = LAPCreditFacilityAgreementDataSet.buildApplicant(cf);
        System.assertEquals('RAVI KUMAR', app.get('nameUpper'));
        System.assertEquals('INDIVIDUAL', app.get('constitutionUpper'));
        System.assertEquals('FLAT 1, DELHI', app.get('prefCommUpper'));

        Map<String, Object> sig = LAPCreditFacilityAgreementDataSet.buildApplicantSig(cf, new List<SObject>{ s1 });
        System.assertEquals('Ravi KumarSig One, ', sig.get('individual'));
        System.assertEquals('', sig.get('trust'));
        System.assertEquals('', sig.get('society'));

        List<Object> auths = LAPCreditFacilityAgreementDataSet.buildAuths(new List<SObject>{ s1 });
        System.assertEquals('DIRECTOR', ((Map<String, Object>) auths[0]).get('designationUpper'));
        System.assertEquals('SIG ONE', ((Map<String, Object>) auths[0]).get('nameUpper'));

        Schema.SObjectType primaryType = AuthorizedSignatory__c.Parent_Primary_Applicant__c.getDescribe().getReferenceTo()[0];
        SObject noParent = rec('AuthorizedSignatory__c', new Map<String, Object>{ 'Name' => 'Sig Two' });
        SObject withParent = rec('AuthorizedSignatory__c', new Map<String, Object>{
            'Name' => 'Sig Two', 'Parent_Primary_Applicant__c' => fakeId(primaryType, 1) });
        List<Object> rows = LAPCreditFacilityAgreementDataSet.buildAuthlist(new List<SObject>{ noParent, withParent });
        System.assertEquals('', ((Map<String, Object>) rows[0]).get('display'), 'no parent primary applicant -> blank');
        System.assertEquals('Sig Two, ', ((Map<String, Object>) rows[1]).get('display'));
    }

    @IsTest
    static void coApplicantsGuarantorsAndSlots() {
        SObject c1 = party(1, account('Asha Rao', 'Asha', 'Individual'));
        SObject c2 = party(2, account(null, 'Beta Pvt Ltd', 'Private Limited'));
        SObject sig = rec('AuthorizedSignatory__c', new Map<String, Object>{
            'Name' => 'Signer A', 'Designation_of_Authorized_Signatory__c' => 'Director',
            'Parent_Guarantor_Co_Applicant__c' => c2.Id });
        SObject orphan = rec('AuthorizedSignatory__c', new Map<String, Object>{ 'Name' => 'Nobody' });

        List<Object> rows = LAPCreditFacilityAgreementDataSet.buildCoApps(new List<SObject>{ c1, c2 }, new List<SObject>{ sig, orphan });
        Map<String, Object> r1 = (Map<String, Object>) rows[0];
        Map<String, Object> r2 = (Map<String, Object>) rows[1];
        System.assertEquals(1, r1.get('rowNumber'));
        System.assertEquals('', r1.get('signatoryNames'));
        System.assertEquals('Beta Pvt Ltd', r2.get('name'), 'falls back to Customer__r.Name');
        System.assertEquals('Signer A', r2.get('signatoryNames'));
        System.assertEquals('Director', r2.get('signatoryDesignations'));
        System.assertEquals('PRIVATE LIMITED', r2.get('constitutionUpper'));
        System.assertEquals('Asha Rao,Beta Pvt Ltd', LAPCreditFacilityAgreementDataSet.coAppNameList(new List<SObject>{ c1, c2 }));

        Map<String, Object> out = new Map<String, Object>();
        LAPCreditFacilityAgreementDataSet.putSlots(out, 'coApp', new List<SObject>{ c1 }, 2, 'Customer__r.PAN__c');
        System.assertEquals(1, ((List<Object>) out.get('coApp0')).size());
        System.assertEquals(0, ((List<Object>) out.get('coApp0Na')).size());
        System.assertEquals(0, ((List<Object>) out.get('coApp1')).size());
        System.assertEquals(1, ((List<Object>) out.get('coApp1Na')).size());
        Map<String, Object> slot = (Map<String, Object>) ((List<Object>) out.get('coApp0'))[0];
        System.assertEquals('ASHA RAO', slot.get('nameUpper'));
        System.assertEquals('AAAPA1111A', slot.get('pan'));
        System.assertEquals('Mother', slot.get('motherMaiden'));

        List<Object> g = LAPCreditFacilityAgreementDataSet.buildGuarantors(new List<SObject>{ c1 });
        Map<String, Object> g1 = (Map<String, Object>) g[0];
        System.assertEquals('GC-1', g1.get('name'), 'Conga printed the record Name');
        System.assertEquals('House', g1.get('listOfAssets'));
        System.assertEquals('Signer', g1.get('authSignatoryName'));
    }

    @IsTest
    static void facilityChildrenAndFormatting() {
        SObject roc1 = rec('Charge__c', new Map<String, Object>{ 'Name' => 'ROC MCA Fees_Corp', 'Effective_Amount__c' => 600 });
        SObject roc2 = rec('Charge__c', new Map<String, Object>{
            'Name' => 'ROC Vendor Fee_Corp', 'Effective_Amount__c' => 1770.4, 'Short_Receiveds__c' => 12.5 });
        System.assertEquals('2370', LAPCreditFacilityAgreementDataSet.buildRocTotal(new List<SObject>{ roc1, roc2 }).get('value'));
        System.assertEquals('', LAPCreditFacilityAgreementDataSet.buildRocTotal(new List<SObject>()).get('value'));
        System.assertEquals('600', ((Map<String, Object>) LAPCreditFacilityAgreementDataSet.buildPemi(new List<SObject>{ roc1 })[0]).get('effectiveAmount'));
        Map<String, Object> ch = (Map<String, Object>) LAPCreditFacilityAgreementDataSet.buildChargesShort(new List<SObject>{ roc2 })[0];
        System.assertEquals('12.50', ch.get('shortReceiveds'));
        System.assertEquals('ROC Vendor Fee_Corp', ch.get('name'));

        SObject rd = rec('Repayment_Details__c', new Map<String, Object>{
            'Installment_Start_Date__c' => '2026-01-05', 'UBL_Total_Loan_Tenure_with_PEMI__c' => 121 });
        Map<String, Object> rdRow = (Map<String, Object>) LAPCreditFacilityAgreementDataSet.buildRepaymentDetails(new List<SObject>{ rd })[0];
        System.assertEquals('05-01-2026', rdRow.get('installmentStartDate'));
        System.assertEquals('121', rdRow.get('totalTenureWithPemi'));

        SObject sec = rec('Security__c', new Map<String, Object>{
            'Securities__r' => withType('Securities__c', new Map<String, Object>{ 'Name' => 'Property 1', 'City__c' => 'Delhi' }) });
        Map<String, Object> secRow = (Map<String, Object>) LAPCreditFacilityAgreementDataSet.buildSecurities(new List<SObject>{ sec })[0];
        System.assertEquals('Property 1', secRow.get('name'));
        System.assertEquals('Delhi', secRow.get('city'));

        SObject pd = rec('Payment_Details__c', new Map<String, Object>{ 'Account_Holder_Name__c' => 'Holder', 'Split_Amount__c' => 1000 });
        Map<String, Object> pdRow = (Map<String, Object>) LAPCreditFacilityAgreementDataSet.buildPayments(new List<SObject>{ pd })[0];
        System.assertEquals(1, pdRow.get('rowNumber'));
        System.assertEquals('1000', pdRow.get('splitAmount'));
        System.assertEquals('Holder', pdRow.get('accountHolderName'));

        SObject bs = rec('Banking_Summary__c', new Map<String, Object>());
        System.assertEquals(0, LAPCreditFacilityAgreementDataSet.buildBankingSummary(new List<SObject>{ bs }).size(), 'no due date, no row');

        System.assertEquals('', LAPCreditFacilityAgreementDataSet.num(null));
        System.assertEquals('abc', LAPCreditFacilityAgreementDataSet.num('abc'));
        System.assertEquals('7', LAPCreditFacilityAgreementDataSet.num(7));
        System.assertEquals('', LAPCreditFacilityAgreementDataSet.dateStr(null, 'dd-MM-yyyy'));
        System.assertEquals('x', LAPCreditFacilityAgreementDataSet.dateStr('x', 'dd-MM-yyyy'));
        System.assertNotEquals('', LAPCreditFacilityAgreementDataSet.dateStr(Datetime.now(), 'dd-MM-yyyy'));
        System.assertEquals('', LAPCreditFacilityAgreementDataSet.up(null));
        System.assertEquals(false, LAPCreditFacilityAgreementDataSet.fieldExists('No_Such_Object__x', 'Name'));
        System.assertEquals(false, LAPCreditFacilityAgreementDataSet.fieldExists('Security__c', 'No_Such__r.Name'));
        System.assertEquals(true, LAPCreditFacilityAgreementDataSet.fieldExists('Security__c', 'Securities__r.City__c'));
        System.assertEquals(null, LAPCreditFacilityAgreementDataSet.val(sec, 'Securities__r.No_Such_Field__c'));
        System.assertEquals(null, LAPCreditFacilityAgreementDataSet.val(null, 'Name'));
        System.assertEquals(0, LAPCreditFacilityAgreementDataSet.query('Charge__c', new List<String>{ 'Id' },
            'No_Such_Field__c = :p0', new Map<String, Object>{ 'p0' => 'x' }, null).size(), 'bad filter -> empty, no exception');
        System.assertEquals('', LAPCreditFacilityAgreementDataSet.sumOf('Charge__c', 'Effective_Amount__c',
            'No_Such_Field__c = :p0', new Map<String, Object>{ 'p0' => 'x' }));
        System.assertEquals('', LAPCreditFacilityAgreementDataSet.sumOf('Charge__c', 'Effective_Amount__c',
            'Credit_Facility__c = :p0', new Map<String, Object>{ 'p0' => fakeId(Credit_Facility__c.SObjectType, 2) }));
    }
}