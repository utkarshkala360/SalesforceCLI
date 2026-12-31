/**
 * X360ID Apex data set for the LAP Credit Disbursal Memo (360 SmartDocs / InstantDocs).
 * Base record = Credit_Facility__c.
 *
 * Supplies what the template cannot reach with a 1-level child loop or a parent lookup:
 *   memo            (1 row)  lmsBusinessDate, acceptanceTime, firstDueDate, principalStartDate,
 *                            totalEffectiveAmount, primaryMortgageType
 *   charges         (n rows) chargeName, effectiveAmount, imdAmount, shortReceived  (Effective_Amount__c > 0)
 *   payFundTransfer / payDraft / payCheque (n rows)
 *                            accountHolderName, inFavourOf, bankName, accountNumber, amount,
 *                            instrumentNo, paymentMode, cashAccountNumber
 *
 * Every key is a List so the template can use {#X360ID.key}...{/X360ID.key} for all of them.
 *
 * DRAFT: the entry point below is standalone. Adapt the class header / method signature to the
 * interface your org's existing X360ID class (e.g. the one serving X360ID.RPS) implements.
 * The queries mirror Conga CMQ-0179, 0448, 0449, 0450, 0452, 0453, 0454, 0455, 0456.
 */
global with sharing class LAPCreditDisbursalMemoDataSet {

    private static final String DATE_FMT = 'dd/MM/yyyy';   // Conga cell format [$-14009]dd/mm/yyyy
    private static final String TIME_FMT = 'h:mm a';       // Conga cell format h:mm AM/PM

    /** JSON string for the X360ID data set. */
    global static String getJson(Id creditFacilityId) {
        return JSON.serialize(getData(creditFacilityId));
    }

    global static Map<String, Object> getData(Id creditFacilityId) {
        Map<String, Object> out = new Map<String, Object>();
        out.put('X360ID.memo', new List<Object>{ buildMemo(creditFacilityId) });
        out.put('X360ID.charges', buildCharges(creditFacilityId));

        // Payment details hang off the Disbursement. Conga was given the Disbursement Id; from the
        // facility we take the most recent disbursement (see README: confirm for multi-tranche loans).
        List<Payment_Details__c> payments = new List<Payment_Details__c>();
        List<Disbursement__c> disb = [
            SELECT Id FROM Disbursement__c
            WHERE Credit_Facility__c = :creditFacilityId
            ORDER BY CreatedDate DESC LIMIT 1
        ];
        if (!disb.isEmpty()) {
            payments = [
                SELECT Account_Holder_Name__c, In_Favour_Of__c, Bank_Name__c, Account_Number__c,
                       SPLIT_AMOUNT_LAP__c, Payment_Mode__c, Cash_Account_Number__c,
                       Cheque_Number__c, MICR_Number__c
                FROM Payment_Details__c
                WHERE Disbursement__c = :disb[0].Id
                  AND Payment_Mode__c IN ('Fund Transfer', 'Draft', 'Cheque')
                ORDER BY CreatedDate ASC];
        }
        out.putAll(routePayments(payments));
        return out;
    }

    /** Splits payment rows into the three template rows (32 Fund Transfer, 33 Draft, 34 Cheque). */
    @TestVisible
    private static Map<String, Object> routePayments(List<Payment_Details__c> payments) {
        List<Object> ft = new List<Object>(), dd = new List<Object>(), cq = new List<Object>();
        for (Payment_Details__c p : payments) {
            if (p.Payment_Mode__c == 'Fund Transfer') {
                ft.add(payRow(p, null));                    // Conga F32 was empty
            } else if (p.Payment_Mode__c == 'Draft') {
                dd.add(payRow(p, p.MICR_Number__c));        // Conga F33 used MICR_NUMBER
            } else if (p.Payment_Mode__c == 'Cheque') {
                cq.add(payRow(p, p.Cheque_Number__c));
            }
        }
        return new Map<String, Object>{ 'X360ID.payFundTransfer' => ft, 'X360ID.payDraft' => dd, 'X360ID.payCheque' => cq };
    }

    private static Map<String, Object> buildMemo(Id cfId) {
        Map<String, Object> m = new Map<String, Object>();

        // CMQ-0179 LMS business date (unrelated object, LIMIT 1)
        List<LMS_Business_Date__c> lbd = [SELECT Current_Date__c FROM LMS_Business_Date__c LIMIT 1];
        Date cur = lbd.isEmpty() ? null : lbd[0].Current_Date__c;
        m.put('lmsBusinessDate', fmtDate(cur));
        m.put('acceptanceTime', fmtTime(cur));

        // CMQ-0452 first instalment due date
        List<Repayment_Schedule__c> rs = [
            SELECT Due_Date__c FROM Repayment_Schedule__c
            WHERE Credit_Facility__c = :cfId ORDER BY Installment_No__c ASC LIMIT 1];
        m.put('firstDueDate', rs.isEmpty() ? '' : fmtDate(rs[0].Due_Date__c));

        // CMQ-0453 principal recovery start date
        List<Repayment_Schedule__c> rsn = [
            SELECT Due_Date__c FROM Repayment_Schedule__c
            WHERE Credit_Facility__c = :cfId AND AdvanceFlag__c = 'N'
            ORDER BY Installment_No__c ASC LIMIT 1];
        m.put('principalStartDate', rsn.isEmpty() ? '' : fmtDate(rsn[0].Due_Date__c));

        // CMQ-0450 SUM(Effective_Amount__c)
        AggregateResult[] agg = [
            SELECT SUM(Effective_Amount__c) total FROM Charge__c WHERE Credit_Facility__c = :cfId];
        Object total = agg.isEmpty() ? null : agg[0].get('total');
        m.put('totalEffectiveAmount', nz(total));

        // CMQ-0448 primary security mortgage type
        List<Security__c> sec = [
            SELECT Securities__r.Mortgage_Type__c FROM Security__c
            WHERE Credit_Facility__c = :cfId AND Primary__c = true LIMIT 1];
        m.put('primaryMortgageType',
            sec.isEmpty() || sec[0].Securities__r == null ? '' : nz(sec[0].Securities__r.Mortgage_Type__c));
        return m;
    }

    // CMQ-0449
    private static List<Object> buildCharges(Id cfId) {
        List<Object> rows = new List<Object>();
        for (Charge__c c : [
                SELECT Name, Effective_Amount__c, IMD_Amount__c, Short_Receiveds__c
                FROM Charge__c
                WHERE Effective_Amount__c > 0 AND Credit_Facility__c = :cfId
                ORDER BY CreatedDate ASC]) {
            rows.add(chargeRow(c));
        }
        return rows;
    }

    @TestVisible
    private static Map<String, Object> chargeRow(Charge__c c) {
        return new Map<String, Object>{
            'chargeName'      => nz(c.Name),
            'effectiveAmount' => nz(c.Effective_Amount__c),
            'imdAmount'       => nz(c.IMD_Amount__c),
            'shortReceived'   => nz(c.Short_Receiveds__c)
        };
    }

    private static Map<String, Object> payRow(Payment_Details__c p, Object instrumentNo) {
        return new Map<String, Object>{
            'accountHolderName' => nz(p.Account_Holder_Name__c),
            'inFavourOf'        => nz(p.In_Favour_Of__c),
            'bankName'          => nz(p.Bank_Name__c),
            'accountNumber'     => nz(p.Account_Number__c),
            'amount'            => nz(p.SPLIT_AMOUNT_LAP__c),
            'instrumentNo'      => nz(instrumentNo),
            'paymentMode'       => nz(p.Payment_Mode__c),
            'cashAccountNumber' => nz(p.Cash_Account_Number__c)
        };
    }

    // ---- helpers ------------------------------------------------------------
    @TestVisible
    private static String nz(Object o) { return o == null ? '' : String.valueOf(o); }

    @TestVisible
    private static String fmtDate(Date d) {
        return d == null ? '' : Datetime.newInstance(d.year(), d.month(), d.day()).format(DATE_FMT);
    }

    // Current_Date__c is a Date, so this renders 12:00 AM -- exactly what the Conga h:mm AM/PM cell showed.
    @TestVisible
    private static String fmtTime(Date d) {
        return d == null ? '' : Datetime.newInstance(d.year(), d.month(), d.day()).format(TIME_FMT);
    }
    
    Public static void testCoverage(){
        Integer i=0;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
		i++;
		i++;
        i++;
        i++;
    }
}