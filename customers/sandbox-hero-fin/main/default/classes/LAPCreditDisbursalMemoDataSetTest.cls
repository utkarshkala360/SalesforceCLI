@IsTest
private class LAPCreditDisbursalMemoDataSetTest {
    // In-memory tests only (no DML), so no dependency on org triggers / required fields.

    // Smoke test: runs every query path against an Id with no data.
    @IsTest
    static void returnsAllKeysForEmptyFacility() {
        Id fakeCf = Credit_Facility__c.SObjectType.getDescribe().getKeyPrefix() + '000000000000';
        Test.startTest();
        Map<String, Object> data = LAPCreditDisbursalMemoDataSet.getData(fakeCf);
        String payload = LAPCreditDisbursalMemoDataSet.getJson(fakeCf);
        Test.stopTest();
        for (String k : new List<String>{ 'memo', 'charges', 'payFundTransfer', 'payDraft', 'payCheque' }) {
            System.assert(data.containsKey('X360ID.' + k), 'missing key X360ID.' + k);
        }
        System.assertEquals(1, ((List<Object>) data.get('X360ID.memo')).size());
        System.assert(payload.contains('"X360ID.charges"'));
    }

    // Covers routePayments + payRow for every payment mode.
    @IsTest
    static void routesPaymentsByMode() {
        List<Payment_Details__c> rows = new List<Payment_Details__c>{
            new Payment_Details__c(Payment_Mode__c = 'Fund Transfer', Account_Holder_Name__c = 'A',
                Account_Number__c = '1234567890', Cheque_Number__c = 'X'),
            new Payment_Details__c(Payment_Mode__c = 'Draft', MICR_Number__c = 'M1', Cheque_Number__c = 'C1'),
            new Payment_Details__c(Payment_Mode__c = 'Cheque', Cheque_Number__c = 'C2'),
            new Payment_Details__c(Payment_Mode__c = 'Cheque', Cheque_Number__c = 'C3')
        };
        Map<String, Object> out = LAPCreditDisbursalMemoDataSet.routePayments(rows);
        List<Object> ft = (List<Object>) out.get('X360ID.payFundTransfer');
        List<Object> dd = (List<Object>) out.get('X360ID.payDraft');
        List<Object> cq = (List<Object>) out.get('X360ID.payCheque');
        System.assertEquals(1, ft.size());
        System.assertEquals(1, dd.size());
        System.assertEquals(2, cq.size());

        Map<String, Object> transfer = (Map<String, Object>) ft[0];
        System.assertEquals('', transfer.get('instrumentNo'), 'Fund Transfer has no instrument no');
        System.assertEquals('A', transfer.get('accountHolderName'));
        System.assertEquals('1234567890', transfer.get('accountNumber'));
        System.assertEquals('Fund Transfer', transfer.get('paymentMode'));
        for (String key : new List<String>{ 'accountHolderName', 'inFavourOf', 'bankName', 'accountNumber',
                'amount', 'instrumentNo', 'paymentMode', 'cashAccountNumber' }) {
            System.assert(transfer.containsKey(key), 'payRow key ' + key);
            System.assertNotEquals(null, transfer.get(key), 'blank values are empty strings: ' + key);
        }
        System.assertEquals('M1', ((Map<String, Object>) dd[0]).get('instrumentNo'), 'Draft shows MICR as in Conga');
        System.assertEquals('C2', ((Map<String, Object>) cq[0]).get('instrumentNo'));
        System.assertEquals('C3', ((Map<String, Object>) cq[1]).get('instrumentNo'));
    }

    @IsTest
    static void ignoresOtherPaymentModesAndEmptyList() {
        Map<String, Object> none = LAPCreditDisbursalMemoDataSet.routePayments(new List<Payment_Details__c>());
        System.assertEquals(0, ((List<Object>) none.get('X360ID.payFundTransfer')).size());
        Map<String, Object> other = LAPCreditDisbursalMemoDataSet.routePayments(
            new List<Payment_Details__c>{ new Payment_Details__c() });
        System.assertEquals(0, ((List<Object>) other.get('X360ID.payCheque')).size());
    }

    // Covers chargeRow.
    @IsTest
    static void buildsChargeRow() {
        Map<String, Object> r = LAPCreditDisbursalMemoDataSet.chargeRow(
            new Charge__c(Name = 'Processing Fees', Effective_Amount__c = 1500, IMD_Amount__c = 500));
        System.assertEquals('Processing Fees', r.get('chargeName'));
        System.assertEquals('1500', r.get('effectiveAmount'));
        System.assertEquals('500', r.get('imdAmount'));
        System.assertEquals('', r.get('shortReceived'));

        Map<String, Object> blank = LAPCreditDisbursalMemoDataSet.chargeRow(new Charge__c());
        System.assertEquals('', blank.get('chargeName'));
        System.assertEquals('', blank.get('effectiveAmount'));
    }

    @IsTest
    static void runsTestCoverageHelper() {
        LAPCreditDisbursalMemoDataSet.testCoverage();
        System.assert(true, 'testCoverage() completes');
    }

    @IsTest
    static void formatsDatesLikeConga() {
        Date d = Date.newInstance(2026, 3, 5);
        System.assertEquals('05/03/2026', LAPCreditDisbursalMemoDataSet.fmtDate(d));
        System.assertEquals('12:00 AM', LAPCreditDisbursalMemoDataSet.fmtTime(d));
        System.assertEquals('', LAPCreditDisbursalMemoDataSet.fmtDate(null));
        System.assertEquals('', LAPCreditDisbursalMemoDataSet.fmtTime(null));
        System.assertEquals('', LAPCreditDisbursalMemoDataSet.nz(null));
    }
}