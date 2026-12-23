/**
 * Tests for LAPAppFormEntityDataSet.
 * The class builds its rows inside loops over query results, so real records are needed to cover it.
 * Unrelated trigger logic is bypassed with the org's own static switches while the data is inserted.
 */
@IsTest
private class LAPAppFormEntityDataSetTest {
  @TestSetup
  static void setupData() {
    AccountTriggerHandler.stopAccTrigger = true;
    CAS_UBL_AddressTriggerHandler.stopAddressTrigger = true;
    CheckRecursiveTrigger.triggerMonitor.put('Gaur_RestartJourney_invoke', 3);

    insert new LMS_Business_Date__c(Current_Date__c = Date.today());

    Account applicant = entity('Applicant Pvt Ltd');
    Account coCorp = entity('Coapp Pvt Ltd');
    Account guCorp = entity('Guarantor Pvt Ltd');
    Account coInd = person('Asha', 'Rao');
    Account guInd = person('Ravi', 'Kumar');
    insert new List<Account>{ applicant, coCorp, guCorp };
    insert new List<Account>{ coInd, guInd };

    Opportunity opp = new Opportunity(
      Name = 'LAP App Form Test',
      StageName = 'Assessment by ACM',
      CloseDate = Date.today().addMonths(1),
      AccountId = applicant.Id,
      Product_Line__c = 'LAP',
      Requested_Loan_Amount__c = 500000
    );
    insert opp;

    Guarantor_Co_Applicant__c p1 = party(opp.Id, coCorp.Id, 'Co-Applicant');
    Guarantor_Co_Applicant__c p2 = party(opp.Id, guCorp.Id, 'Guarantor');
    Guarantor_Co_Applicant__c p3 = party(opp.Id, coInd.Id, 'Co-Applicant');
    Guarantor_Co_Applicant__c p4 = party(opp.Id, guInd.Id, 'Guarantor');
    insert new List<Guarantor_Co_Applicant__c>{ p1, p2, p3, p4 };

    insert new List<Address__c>{
      address(applicant.Id, null, 'Registered Address', false, 'Owned'),
      address(applicant.Id, null, 'Permanent Address', false, 'Rented'),
      address(applicant.Id, null, 'Office Address', true, 'Rented'),
      address(coCorp.Id, p1.Id, 'Registered Address', false, 'Owned'),
      address(coCorp.Id, p1.Id, 'Permanent Address', false, 'Rented'),
      address(coCorp.Id, p1.Id, 'Office Address', true, 'Rented'),
      // no 'Registered Address' row and no primary office: covers the fallbacks
      registeredOffice(
        address(guCorp.Id, p2.Id, 'Office Address', false, 'Owned')
      ),
      address(coInd.Id, p3.Id, 'As Per OVD', true, 'Owned'),
      address(guInd.Id, p4.Id, 'Permanent Address', false, 'Rented')
    };

    insert new Primary_Applicant__c(
      Loan_Application__c = opp.Id,
      Customer__c = applicant.Id
    );
  }

  private static Account entity(String name) {
    return new Account(
      Name = name,
      RecordTypeId = HeroFinCorpConstants.LAPCorporateRecordTypeId,
      Type__c = 'Entity',
      Organization_constitution__c = 'Private Limited',
      Preferred_Communication_Address__c = 'Office Address',
      Date_of_Incorporation__c = Date.newInstance(2010, 4, 1)
    );
  }

  private static Account person(String firstName, String lastName) {
    return new Account(
      FirstName = firstName,
      LastName = lastName,
      Salutation = 'Mr.',
      RecordTypeId = HeroFinCorpConstants.LAPIndividualRecordTypeId,
      Type__c = 'Individual',
      Organization_constitution__c = 'Individual',
      DOB__c = Date.newInstance(1985, 1, 15)
    );
  }

  private static Guarantor_Co_Applicant__c party(
    Id oppId,
    Id customerId,
    String type
  ) {
    return new Guarantor_Co_Applicant__c(
      Credit_Application__c = oppId,
      Customer__c = customerId,
      Type__c = type,
      Co_Applicant_Type__c = type == 'Co-Applicant'
        ? 'Financial Co-Applicant'
        : null, // mandatory for LAP
      RecordTypeId = type == 'Guarantor'
        ? HeroFinCorpConstants.GuarantorRecordTypeId
        : HeroFinCorpConstants.CoApplicantRecordTypeId
    );
  }

  private static Address__c address(
    Id customerId,
    Id partyId,
    String type,
    Boolean isPrimary,
    String propertyType
  ) {
    return new Address__c(
      Customer__c = customerId,
      Guarantor_Co_Applicant__c = partyId,
      Address_Type__c = type,
      Address__c = 'Plot 5, Sector 18',
      City__c = 'Gurgaon',
      State__c = 'Haryana',
      Pin__c = '122001',
      Landmark__c = 'Near Park',
      Property_Type__c = propertyType,
      IsPrimary__c = isPrimary,
      Current__c = true
    );
  }

  private static Address__c registeredOffice(Address__c a) {
    a.Registered_Address__c = true;
    return a;
  }

  private static Map<String, Object> onlyRow(
    Map<String, Object> data,
    String key
  ) {
    List<Object> rows = (List<Object>) data.get(key);
    System.assertEquals(1, rows.size(), 'rows for ' + key);
    return (Map<String, Object>) rows[0];
  }

  @IsTest
  static void buildsAllSectionsForPopulatedOpportunity() {
    Opportunity opp = [
      SELECT Id
      FROM Opportunity
      WHERE Name = 'LAP App Form Test'
      LIMIT 1
    ];

    Test.startTest();
    Map<String, Object> data = LAPAppFormEntityDataSet.getData(opp.Id);
    Test.stopTest();

    Map<String, Object> applicant = onlyRow(data, 'applicant');
    System.assertEquals('Applicant Pvt Ltd', applicant.get('signatureName'));
    System.assertEquals('NA', applicant.get('tanOrNA'));
    System.assertEquals(
      'Plot 5, Sector 18, Gurgaon, Haryana',
      applicant.get('commAddress')
    );
    System.assertEquals('122001', applicant.get('commPin'));
    System.assertEquals(
      'NA',
      applicant.get('mobile'),
      'blank value used by the Individual form'
    );

    Map<String, Object> regAddr = onlyRow(data, 'appRegAddress');
    System.assertEquals('GURGAON', regAddr.get('city'));
    System.assertEquals(
      'NA',
      regAddr.get('tel'),
      'blank value in an applicant address'
    );
    System.assertEquals(
      'Correspondence/',
      onlyRow(data, 'appPermAddress').get('correspondencePrefix')
    );
    System.assertEquals(
      'Current ',
      onlyRow(data, 'appOfficeAddress').get('currentPrefix')
    );
    Map<String, Object> vintage = onlyRow(data, 'applicantAddress');
    System.assertEquals(
      'Near Park',
      vintage.get('landmark'),
      'populated value'
    );
    System.assertEquals(
      'NA',
      vintage.get('stayDurationAtCityYear'),
      'blank value'
    );
    List<Object> primaryRows = (List<Object>) data.get('primaryAppl');
    System.assert(!primaryRows.isEmpty(), 'primary applicant row');
    System.assertEquals(
      'NA',
      ((Map<String, Object>) primaryRows[0]).get('legalEntityIdentifier'),
      'blank value'
    );

    Map<String, Object> coCorp = onlyRow(data, 'coAppCorp');
    System.assertEquals('COAPP PVT LTD', coCorp.get('name'));
    System.assertEquals('01/04/2010', coCorp.get('dateOfIncorporation'));
    System.assertEquals('PLOT 5, SECTOR 18', coCorp.get('regAddress'));
    System.assertEquals('GURGAON', coCorp.get('permCity'));
    System.assertEquals('122001', coCorp.get('offPin'));

    Map<String, Object> guCorp = onlyRow(data, 'guarantorCorp');
    System.assertEquals(
      'PLOT 5, SECTOR 18',
      guCorp.get('regAddress'),
      'office flagged as registered is used'
    );
    System.assertEquals(
      'NA',
      guCorp.get('permAddress'),
      'no permanent address record'
    );

    // blank values print NA, populated values are unchanged
    System.assertEquals('NA', coCorp.get('tanNumber'), 'blank value');
    System.assertEquals(
      'NA',
      coCorp.get('regTel'),
      'blank value in an address block'
    );
    System.assertEquals(
      'PRIVATE LIMITED',
      coCorp.get('constitution'),
      'populated value'
    );
    System.assertEquals(
      '1',
      coCorp.get('rowNumber'),
      'counters are not affected'
    );

    Map<String, Object> coInd = onlyRow(data, 'coAppInd');
    System.assertEquals('MR.', coInd.get('salutationDisplay'));
    System.assertEquals('122001', coInd.get('ovdPincode'));
    System.assertEquals(
      'Paste Customer Photograph here',
      coInd.get('photoPlaceholder')
    );
    System.assertEquals('NA', coInd.get('fatherName'), 'blank value');
    System.assertEquals('NA', coInd.get('passportExpiry'), 'blank date');
    System.assertEquals('NA', coInd.get('udidIfDisabled'), 'not disabled');
    System.assertEquals(
      'NA',
      onlyRow(data, 'guarantorInd').get('motherMaidenName'),
      'blank value'
    );

    System.assertEquals(
      4,
      ((List<Object>) data.get('guaCoApp')).size(),
      'signature block'
    );
    System.assertEquals(
      1,
      ((List<Object>) data.get('coAppInd1')).size(),
      'first slot filled'
    );
    System.assertEquals(
      0,
      ((List<Object>) data.get('coAppInd2')).size(),
      'second slot empty'
    );
  }

  @IsTest
  static void returnsAllKeysForEmptyOpportunity() {
    Id fakeOpp =
      Opportunity.SObjectType.getDescribe().getKeyPrefix() + '000000000000';
    Test.startTest();
    Map<String, Object> data = LAPAppFormEntityDataSet.getData(fakeOpp);
    String payload = LAPAppFormEntityDataSet.getWrapperJson(fakeOpp);
    Test.stopTest();
    Map<String, Object> wrapper = (Map<String, Object>) JSON.deserializeUntyped(
      payload
    );
    for (
      String k : new List<String>{
        'applicant',
        'appRegAddress',
        'appPermAddress',
        'appOfficeAddress',
        'primaryAppl',
        'coAppCorp',
        'guarantorCorp',
        'coAppInd',
        'guarantorInd',
        'collaterals',
        'guaCoApp'
      }
    ) {
      System.assert(data.containsKey(k), 'missing key ' + k);
      System.assert(
        wrapper.containsKey('X360ID.' + k),
        'missing wrapper key X360ID.' + k
      );
      System.assertEquals(
        0,
        (Integer) wrapper.get('X360ID.' + k + 'Count'),
        'count for ' + k
      );
    }
  }

  @IsTest
  static void naReplacesOnlyBlankValues() {
    System.assertEquals('NA', LAPAppFormEntityDataSet.na(null));
    System.assertEquals('NA', LAPAppFormEntityDataSet.na(''));
    System.assertEquals('NA', LAPAppFormEntityDataSet.na('   '));
    System.assertEquals('Delhi', LAPAppFormEntityDataSet.na('Delhi'));
    System.assertEquals('0', LAPAppFormEntityDataSet.na(0), 'zero is a value');
  }

  @IsTest
  static void formatsIndianAmounts() {
    System.assertEquals('25,00,000', LAPAppFormEntityDataSet.inr('2500000'));
    System.assertEquals(
      '3,00,00,000',
      LAPAppFormEntityDataSet.inr('30000000.00')
    );
    System.assertEquals('-1,234.50', LAPAppFormEntityDataSet.inr('-1234.50'));
    System.assertEquals('999', LAPAppFormEntityDataSet.inr('999'));
    System.assertEquals('abc', LAPAppFormEntityDataSet.inr('abc'));
    System.assertEquals('', LAPAppFormEntityDataSet.inr(''));
  }

  @IsTest
  static void cleansAddressLine() {
    System.assertEquals('', LAPAppFormEntityDataSet.cleanAddress(null));
    Address__c a = new Address__c(
      Address__c = 'Plot 5, Sector 18, Sector 18, 122001, Haryana, India',
      City__c = 'Gurgaon',
      State__c = 'Haryana',
      Pin__c = '122001'
    );
    System.assertEquals(
      'Plot 5, Sector 18, Gurgaon, Haryana',
      LAPAppFormEntityDataSet.cleanAddress(a)
    );
  }

  @IsTest
  static void passesOnOnlyLivePhotoLinks() {
    String base = 'https://example.com/photo.jpg';
    String signedNow = Datetime.now().formatGmt('yyyyMMdd\'T\'HHmmss\'Z\'');
    String live = base + '?X-Amz-Date=' + signedNow + '&X-Amz-Expires=604800';
    String expired = base + '?X-Amz-Date=20200101T000000Z&X-Amz-Expires=604800';
    String malformed =
      base + '?X-Amz-Date=ABCDEFGHTIJKLMNZ&X-Amz-Expires=604800';
    System.assertEquals('', LAPAppFormEntityDataSet.livePhotoUrl(null));
    System.assertEquals(
      base,
      LAPAppFormEntityDataSet.livePhotoUrl(base),
      'not pre-signed'
    );
    System.assertEquals(live, LAPAppFormEntityDataSet.livePhotoUrl(live));
    System.assertEquals('', LAPAppFormEntityDataSet.livePhotoUrl(expired));
    System.assertEquals('', LAPAppFormEntityDataSet.livePhotoUrl(malformed));
  }
}
