@IsTest
private class LAPAppFormEntityDataSetTest {
    // Smoke test: every query path runs (dynamic SOQL + field filtering) against an Opportunity with
    // no related data. Extend with real Account / Guarantor_Co_Applicant__c / Address__c / Security__c
    // records once the required fields for those objects are known, to reach deploy coverage.
    @IsTest
    static void returnsAllKeysForEmptyOpportunity() {
        Id fakeOpp = Opportunity.SObjectType.getDescribe().getKeyPrefix() + '000000000000';
        Test.startTest();
        Map<String, Object> data = LAPAppFormEntityDataSet.getData(fakeOpp);
        String payload = LAPAppFormEntityDataSet.getWrapperJson(fakeOpp);
        Test.stopTest();
        Map<String, Object> wrapper = (Map<String, Object>) JSON.deserializeUntyped(payload);
        for (String k : new List<String>{ 'applicant', 'appRegAddress', 'appPermAddress', 'appOfficeAddress', 'primaryAppl',
                'coAppCorp', 'guarantorCorp', 'coAppInd', 'guarantorInd', 'collaterals', 'guaCoApp' }) {
            System.assert(data.containsKey(k), 'missing key ' + k);
            System.assert(wrapper.containsKey('X360ID.' + k), 'missing wrapper key X360ID.' + k);
            System.assertEquals(0, (Integer) wrapper.get('X360ID.' + k + 'Count'), 'count for ' + k);
        }
    }
}