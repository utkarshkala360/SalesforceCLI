/**
 * Tests for HDFCLifeInsuranceLAPDataSet.
 * No DML: party rows are in-memory SObjects built by JSON deserialisation, and the live queries are
 * exercised with well-formed Ids that have no record.
 */
@IsTest
private class HDFCLifeInsuranceLAPDataSetTest {

    private static Id fakeId(Schema.SObjectType t, Integer n) {
        String s = String.valueOf(n);
        return Id.valueOf(t.getDescribe().getKeyPrefix() + '000000000000'.left(12 - s.length()) + s);
    }

    private static Guarantor_Co_Applicant__c party(Integer n, String customerName) {
        Map<String, Object> m = new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'type' => 'Guarantor_Co_Applicant__c' },
            'Id'         => fakeId(Guarantor_Co_Applicant__c.SObjectType, n)
        };
        if (customerName != null) {
            m.put('Customer__r', new Map<String, Object>{
                'attributes' => new Map<String, Object>{ 'type' => 'Account' },
                'Name'       => customerName
            });
        }
        return (Guarantor_Co_Applicant__c) JSON.deserialize(JSON.serialize(m), Guarantor_Co_Applicant__c.class);
    }

    private static Map<String, Object> parse(String json) {
        return (Map<String, Object>) System.JSON.deserializeUntyped(json);
    }

    // ── HDFC Life LAP ──

    @IsTest
    static void hdfcUnknownInsuranceReturnsOnlyEmptyCoBorrowers() {
        Test.startTest();
        Map<String, Object> m = parse(HDFCLifeInsuranceLAPDataSet.getWrapperJson(fakeId(Insurance__c.SObjectType, 1)));
        Test.stopTest();
        System.assertEquals(new Set<String>{ 'X360ID.coBorrowers' }, m.keySet(), 'only the key the template uses');
        System.assertEquals(0, ((List<Object>) m.get('X360ID.coBorrowers')).size());
    }

    @IsTest
    static void hdfcBuildsRowsAndPrintsNaForMissingNames() {
        List<Object> rows = HDFCLifeInsuranceLAPDataSet.buildCoBorrowers(new List<Guarantor_Co_Applicant__c>{
            party(1, 'Asha Verma'), party(2, null)
        });
        System.assertEquals(2, rows.size());
        System.assertEquals('Asha Verma', ((Map<String, Object>) rows[0]).get('name'));
        System.assertEquals('NA', ((Map<String, Object>) rows[1]).get('name'), 'missing name');
        System.assertEquals(0, HDFCLifeInsuranceLAPDataSet.buildCoBorrowers(null).size());
    }

    @IsTest
    static void hdfcQueryPartiesIsNullSafe() {
        System.assertEquals(0, HDFCLifeInsuranceLAPDataSet.queryParties(new Set<Id>{ fakeId(Opportunity.SObjectType, 1), null }).size());
        System.assertEquals(0, HDFCLifeInsuranceLAPDataSet.queryParties(null).size());
        System.assertEquals(new Set<String>{ 'Guarantor', 'Co-Applicant' }, HDFCLifeInsuranceLAPDataSet.CO_BORROWER_RECORD_TYPES);
    }

    // ── ICICI Lombard LAP ──

    @IsTest
    static void iciciLombardReturnsEmptyWrapper() {
        Map<String, Object> m = parse(HDFCLifeInsuranceLAPDataSet.getIciciLombardLapWrapperJson(fakeId(Insurance__c.SObjectType, 2)));
        System.assert(m.isEmpty(), 'ICICI Lombard template is all native tags: no X360ID keys expected');
    }

    // ── ICICI Pru LAP ──

    @IsTest
    static void iciciPruReturnsEmptyWrapper() {
        Map<String, Object> m = parse(HDFCLifeInsuranceLAPDataSet.getIciciPruLapWrapperJson(fakeId(Insurance__c.SObjectType, 7)));
        System.assert(m.isEmpty(), 'ICICI Pru template is all native tags: no X360ID keys expected');
    }

    // ── Kotak Life LAP ──

    @IsTest
    static void kotakLifeReturnsEmptyWrapper() {
        Map<String, Object> m = parse(HDFCLifeInsuranceLAPDataSet.getKotakLifeLapWrapperJson(fakeId(Insurance__c.SObjectType, 8)));
        System.assert(m.isEmpty(), 'Kotak Life template is all native tags: no X360ID keys expected');
    }

    // ── Dispatcher / shared ──

    @IsTest
    static void bulkReturnsEveryRequestedIdAndIgnoresNull() {
        Id a = fakeId(Insurance__c.SObjectType, 3);
        Id b = fakeId(Insurance__c.SObjectType, 4);
        Map<Id, Map<String, Object>> res = HDFCLifeInsuranceLAPDataSet.getWrappers(
            HDFCLifeInsuranceLAPDataSet.HDFC_LIFE_LAP, new Set<Id>{ a, b, null });
        System.assertEquals(new Set<Id>{ a, b }, res.keySet());
        System.assertEquals(0, HDFCLifeInsuranceLAPDataSet.getWrappers(HDFCLifeInsuranceLAPDataSet.ICICI_LOMBARD_LAP, null).size());
        System.assertEquals(0, HDFCLifeInsuranceLAPDataSet.loanApplicationIds(null).size());
        System.assertEquals('NA', HDFCLifeInsuranceLAPDataSet.na(null));
        System.assertEquals('NA', HDFCLifeInsuranceLAPDataSet.na(' '));
        System.assertEquals('Asha', HDFCLifeInsuranceLAPDataSet.na('Asha'));
    }

    @IsTest
    static void insurersAreIsolated() {
        Id ins = fakeId(Insurance__c.SObjectType, 5);
        Map<String, Object> hdfc = HDFCLifeInsuranceLAPDataSet.getWrappers(HDFCLifeInsuranceLAPDataSet.HDFC_LIFE_LAP, new Set<Id>{ ins }).get(ins);
        Map<String, Object> icici = HDFCLifeInsuranceLAPDataSet.getWrappers(HDFCLifeInsuranceLAPDataSet.ICICI_LOMBARD_LAP, new Set<Id>{ ins }).get(ins);
        Map<String, Object> pru = HDFCLifeInsuranceLAPDataSet.getWrappers(HDFCLifeInsuranceLAPDataSet.ICICI_PRU_LAP, new Set<Id>{ ins }).get(ins);
        System.assert(hdfc.containsKey('X360ID.coBorrowers'));
        System.assert(!icici.containsKey('X360ID.coBorrowers'), 'HDFC keys must not leak into ICICI Lombard');
        Map<String, Object> kotak = HDFCLifeInsuranceLAPDataSet.getWrappers(HDFCLifeInsuranceLAPDataSet.KOTAK_LIFE_LAP, new Set<Id>{ ins }).get(ins);
        System.assert(!pru.containsKey('X360ID.coBorrowers'), 'HDFC keys must not leak into ICICI Pru');
        System.assert(!kotak.containsKey('X360ID.coBorrowers'), 'HDFC keys must not leak into Kotak Life');
        System.assertEquals(4, HDFCLifeInsuranceLAPDataSet.PROVIDERS.size());
        // every native-only insurer owns its provider instance, so one can be swapped without touching the others
        List<String> nativeOnly = new List<String>{
            HDFCLifeInsuranceLAPDataSet.ICICI_LOMBARD_LAP, HDFCLifeInsuranceLAPDataSet.ICICI_PRU_LAP, HDFCLifeInsuranceLAPDataSet.KOTAK_LIFE_LAP };
        for (Integer i = 0; i < nativeOnly.size(); i++) {
            for (Integer j = i + 1; j < nativeOnly.size(); j++) {
                System.assert(HDFCLifeInsuranceLAPDataSet.PROVIDERS.get(nativeOnly[i])
                    !== HDFCLifeInsuranceLAPDataSet.PROVIDERS.get(nativeOnly[j]), 'separate provider instances');
            }
        }
    }

    @IsTest
    static void unknownInsurerThrows() {
        for (String insurer : new List<String>{ null, '', 'NOT_REGISTERED' }) {
            try {
                HDFCLifeInsuranceLAPDataSet.getWrapperJson(insurer, fakeId(Insurance__c.SObjectType, 6));
                System.assert(false, 'expected UnknownInsurerException for ' + insurer);
            } catch (HDFCLifeInsuranceLAPDataSet.UnknownInsurerException e) {
                System.assert(e.getMessage().contains('No InstantDocs data set'));
            }
        }
    }
}