/**
 * X360ID Apex data set for the LAP Application Form (Entity) -- 360 SmartDocs / InstantDocs.
 * Base record = Opportunity.
 *
 * Supplies everything the template cannot reach with a parent lookup or a single child loop
 * (playbook rules 1 + 2): applicant addresses, corporate/individual co-applicants and guarantors
 * (incl. their addresses), primary-applicant fields, collaterals and the signature block.
 *
 *   appRegAddress / appPermAddress / appOfficeAddress  (CMQ-0169 / 0170 / 0171, Customer__c = Account)
 *   primaryAppl                                        (CMQ-0473)
 *   coAppCorp / guarantorCorp   + nested addresses     (CMQ-0155 / 0154)
 *   coAppInd  / guarantorInd    + flattened addr*      (CMQ-0156 / 0157)
 *   collaterals                                        (CMQ-0471 Collaterals__r, flattened per facility)
 *   guaCoApp                                           (CMQ-0159)
 *
 * Conga IF logic is computed here (…OrNA, mobileDisplay, salutationDisplay, currentPrefix, …) and
 * Conga '\* Upper' is applied per key (UPPER map), so the template only holds plain {key} tags.
 *
 * Queries are dynamic and drop any field that does not exist in the org (see skippedFields in the
 * debug log), so the class compiles even if one of the VERIFY field names below is wrong.
 *
 * Wrapper contract: same as InstantDocsCustomDocController (the class that serves X360ID.* data sets
 * in this org; there is no separate interface). getWrapperJson returns ONE JSON object whose top-level
 * keys are 'X360ID.<key>' (list of row maps) plus 'X360ID.<key>Count' (Integer). The caller passes
 * that string as 'listOfWrapper' to x360dc.DocumentGeneration.dispatch. Blank values are ''.
 * To use it, route the App Form template to LAPAppFormEntityDataSet.getWrapperJson(recordId) in
 * InstantDocsCustomDocController.resolveWrapperType / buildWrapperJsonForTemplate.
 */
public with sharing class LAPAppFormEntityDataSet {
  private static final String WRAPPER_PREFIX = 'X360ID.';
  private static String Product_Code = '';
  private static final String DATE_FMT = 'dd/MM/yyyy';
  private static final String TICK = '☑'; // ☑
  private static final String BOX = '☐'; // ☐
  @TestVisible
  private static List<String> skippedFields = new List<String>();
  /** Newest live "Customer photograph" image per person: key = applicant Account Id or Guarantor_Co_Applicant__c Id. */
  private static Map<Id, String> photoByPerson = new Map<Id, String>();
  /** Fixed photo slots per individual section (InstantDocs %Img only reads top-level values, never loop rows). */
  private static final Integer PHOTO_SLOTS = 20;

  // Keys Conga rendered with \* Upper, per data-set key (generated from the template build report)
  private static final Map<String, Set<String>> UPPER = new Map<String, Set<String>>{
    'applicant' => new Set<String>{
      'panOrNA',
      'gstinOrNA',
      'udyamOrNA',
      'tanOrNA',
      'ckycOrNA'
    },
    'appRegAddress' => new Set<String>{
      'address',
      'city',
      'landmark',
      'state'
    },
    'appPermAddress' => new Set<String>{
      'address',
      'city',
      'landmark',
      'state'
    },
    'appOfficeAddress' => new Set<String>{
      'city',
      'digiKycActualAddress',
      'state'
    },
    'coAppCorp' => new Set<String>{
      'address',
      'collateralOwner',
      'constitution',
      'contactPersonEmail',
      'contactPersonName',
      'name',
      'natureOfBusiness',
      'partnershipRegistrationNo',
      'registrationNo',
      'registrationStatus',
      'udyamRegistrationNumber',
      'ckycNoOrNA',
      'gstinOrNA',
      'panOrNA'
    },
    'guarantorCorp' => new Set<String>{
      'address',
      'city',
      'state',
      'collateralOwner',
      'constitution',
      'contactPersonEmail',
      'contactPersonName',
      'contactPersonPosition',
      'name',
      'natureOfBusiness',
      'registrationNo',
      'udyamRegistrationNumber',
      'ckycNoOrNA',
      'gstinOrNA',
      'panOrNA'
    },
    'coAppInd' => new Set<String>{
      'addrLandmark',
      'alternatePhoneNumber',
      'collateralOwner',
      'differentlyAbledStatus',
      'fatherName',
      'gender',
      'motherMaidenName',
      'name',
      'ovdAddress',
      'pep',
      'personEmail',
      'relationshipWithApplicant',
      'residentialStatus',
      'ckycNoOrNA',
      'voterIdOrNA',
      'panIndividualOrNA',
      'aadhaarOrNA',
      'passportNoOrNA',
      'dlNoOrNA',
      'alternatePhoneOrNA'
    },
    'guarantorInd' => new Set<String>{
      'alternatePhoneNumber',
      'collateralOwner',
      'differentlyAbledStatus',
      'fatherName',
      'gender',
      'motherMaidenName',
      'ovdAddress',
      'pep',
      'personEmail',
      'relationshipWithApplicant',
      'residentialStatus',
      'ckycNoOrNA',
      'voterIdOrNA',
      'panIndividualOrNA',
      'aadhaarOrNA',
      'passportNoOrNA',
      'dlNoOrNA',
      'alternatePhoneOrNA'
    },
    'collaterals' => new Set<String>{
      'areaOfProperty',
      'natureOfProperty',
      'otherPropertyOwners',
      'ownerName',
      'propertyAddress',
      'usageOfProperty'
    }
  };

  // ------------------------------------------------------------------------------------------
  /**
   * @description Wrapper JSON for an Opportunity, in the InstantDocsCustomDocController format:
   *              {"X360ID.coAppCorp": [...], "X360ID.coAppCorpCount": 2, ...}
   */
  public static String getWrapperJson(Id opportunityId) {
    Map<String, Object> wrapper = new Map<String, Object>();
    Map<String, Object> data = getData(opportunityId);
    for (String key : data.keySet()) {
      Object rows = data.get(key);
      wrapper.put(WRAPPER_PREFIX + key, rows);
      if (rows instanceof List<Object>)
        wrapper.put(
          WRAPPER_PREFIX + key + 'Count',
          ((List<Object>) rows).size()
        );
    }
    return JSON.serialize(wrapper);
  }

  /** Data sets keyed without the X360ID. prefix (used by getWrapperJson and the test). */
  public static Map<String, Object> getData(Id opportunityId) {
    Map<String, Object> out = new Map<String, Object>();
    List<SObject> opps = query(
      'Opportunity',
      new List<String>{
        'Id',
        'AccountId',
        'StageName',
        'Account.RecordType.DeveloperName',
        'Product_Line__c'
      },
      'Id = :p0',
      opportunityId,
      null
    );
    Opportunity opp = opps.isEmpty() ? null : (Opportunity) opps[0];
    Id accountId = opp == null ? null : opp.AccountId;
    String stage = opp == null ? null : opp.StageName;
    String accRt = opp == null
      ? null
      : str(opp, 'Account.RecordType.DeveloperName');
    Product_Code = opp == null ? null : str(opp, 'Product_Line__c');
    loadPhotos(opportunityId);

    // ---- applicant addresses (Address__c.Customer__c = Account) --------------------------
    List<String> addrFields = new List<String>{
      'Id',
      'Address__c',
      'Address_Type__c',
      'City__c',
      'State__c',
      'Pin__c',
      'Landmark__c',
      'STD_Code__c',
      'Tel__c',
      'Property_Type__c',
      'DigiKYC_Actual_Address__c'
    };
    out.put(
      'appRegAddress',
      addressRows(
        'appRegAddress',
        query(
          'Address__c',
          addrFields,
          'Customer__c = :p0 AND ((Address_Type__c = \'Office Address\' AND Registered_Address__c = true) OR Address_Type__c = \'Registered Address\') AND Current__c = true',
          accountId,
          null
        )
      )
    );
    String permType = (accRt != null && accRt.startsWith('UBL'))
      ? 'Office Address'
      : 'Permanent Address'; // CMQ-0170
    out.put(
      'appPermAddress',
      addressRows(
        'appPermAddress',
        query(
          'Address__c',
          addrFields,
          'Customer__c = :p0 AND Address_Type__c = \'' +
            permType +
            '\' AND Current__c = true',
          accountId,
          null
        )
      )
    );
    out.put(
      'appOfficeAddress',
      addressRows(
        'appOfficeAddress',
        query(
          'Address__c',
          addrFields,
          'Customer__c = :p0 AND IsPrimary__c = true AND Current__c = true',
          accountId,
          'LIMIT 1'
        )
      )
    );

    // ---- applicant (Account) values behind Conga IFs ------------------------------------
    // InstantDocs turns {#Account.X}/{^Account.X} sections into a child sub-query
    // ("First SObject of a nested query must be a child of its outer query"), so the
    // "NA if blank" and "Aadhaar name else name" IFs on Account fields are computed here.
    List<Object> applicant = new List<Object>();
    for (
      SObject a : query(
        'Account',
        new List<String>{
          'Id',
          'Name',
          'Name_as_per_Aadhar__c',
          'PAN__c',
          'GSTIN__c',
          'Udyam_Registration_Number__c',
          'TAN_Number__c',
          'CKYC_No__c',
          'Customer_Photo_URL__c',
          'Contact_Person_Mobile__c',
          'PersonMobilePhone',
          'Phone',
          'Preferred_Communication_Address__c'
        },
        'Id = :p0',
        accountId,
        'LIMIT 1'
      )
    ) {
      List<SObject> accAddrs = addressesByCustomer(new Set<Id>{ accountId })
        .get(accountId);
      SObject ovdA = pickAddress(accAddrs, 'As Per OVD');
      SObject commA = pickAddress(
        accAddrs,
        str(a, 'Preferred_Communication_Address__c')
      );
      String aadharName = str(a, 'Name_as_per_Aadhar__c');
      String appPhoto = photoByPerson.containsKey(accountId)
        ? photoByPerson.get(accountId)
        : livePhotoUrl(str(a, 'Customer_Photo_URL__c'));
      applicant.add(
        upper(
          'applicant',
          new Map<String, Object>{
            'signatureName' => String.isNotBlank(aadharName)
              ? aadharName
              : str(a, 'Name'), // Conga: no \* Upper
            'panOrNA' => orNA(str(a, 'PAN__c')),
            'gstinOrNA' => orNA(str(a, 'GSTIN__c')),
            'udyamOrNA' => orNA(str(a, 'Udyam_Registration_Number__c')),
            'tanOrNA' => orNA(str(a, 'TAN_Number__c')),
            'ckycOrNA' => orNA(str(a, 'CKYC_No__c')),
            // Individual App Form photo box: image when the stored link still works, else Conga's label
            'photoUrl' => appPhoto,
            'photoPlaceholder' => String.isBlank(appPhoto)
              ? 'Paste Customer Photo here'
              : '',
            // Unmasked mobiles (Hero, 2026-11-29): Entity = contact person's mobile, Individual = own mobile; Phone as fallback
            'contactPersonMobile' => na(
              firstNonBlank(str(a, 'Contact_Person_Mobile__c'), str(a, 'Phone'))
            ),
            'mobile' => na(
              firstNonBlank(str(a, 'PersonMobilePhone'), str(a, 'Phone'))
            ),
            // Addresses built from Address__c (Hero, 2026-11-29): clean line in the address box, pin in the Pin box
            'ovdAddress' => na(cleanAddress(ovdA)),
            'ovdPin' => na(ovdA == null ? '' : str(ovdA, 'Pin__c')),
            'commAddress' => na(cleanAddress(commA)),
            'commPin' => na(commA == null ? '' : str(commA, 'Pin__c')),
            'commLandmark' => commA == null
              ? ''
              : cleanLandmark(str(commA, 'Landmark__c'))
          }
        )
      );
      out.put('applicantPhotoUrl', appPhoto);
    }
    out.put('applicant', applicant);

    // ---- applicant primary address (Conga 'Address' / PriAdd query: Address__c of the Account, IsPrimary) --
    // Used by the LAP App Form (Individual): Landmark, Vintage at current address (city years / address months).
    List<Object> applicantAddress = new List<Object>();
    for (
      SObject a : query(
        'Address__c',
        new List<String>{
          'Id',
          'Landmark__c',
          'Stay_Duration_at_City_Year__c',
          'Duration_at_address__c',
          'Duration_at_City__c',
          'Address_Type__c'
        },
        'Customer__c = :p0 AND IsPrimary__c = true',
        accountId,
        'LIMIT 1'
      )
    ) {
      applicantAddress.add(
        new Map<String, Object>{
          'landmark' => na(cleanLandmark(str(a, 'Landmark__c'))),
          'stayDurationAtCityYear' => na(
            str(a, 'Stay_Duration_at_City_Year__c')
          ),
          'durationAtAddress' => na(str(a, 'Duration_at_address__c')),
          'durationAtCity' => str(a, 'Duration_at_City__c'),
          'addressType' => str(a, 'Address_Type__c')
        }
      );
    }
    out.put('applicantAddress', applicantAddress);

    // ---- primary applicant (CMQ-0473) --------------------------------------------------
    List<Object> pa = new List<Object>();
    for (
      SObject r : query(
        'Primary_Applicant__c',
        new List<String>{
          'Id',
          'Total_Aggregate_Exposures__c',
          'Legal_Entity_Identifier__c',
          'Next_Renewal_Date__c'
        },
        'Loan_Application__c = :p0',
        opportunityId,
        null
      )
    ) {
      pa.add(
        new Map<String, Object>{
          'totalAggregateExposures' => na(
            str(r, 'Total_Aggregate_Exposures__c')
          ),
          'legalEntityIdentifier' => na(str(r, 'Legal_Entity_Identifier__c')),
          'nextRenewalDate' => na(dateStr(r, 'Next_Renewal_Date__c'))
        }
      );
    }
    out.put('primaryAppl', pa);

    // ---- co-applicants / guarantors -------------------------------------------------------
    out.put(
      'coAppCorp',
      parties('coAppCorp', opportunityId, 'Co-Applicant', 'Entity', stage)
    );
    out.put(
      'guarantorCorp',
      parties('guarantorCorp', opportunityId, 'Guarantor', 'Entity', stage)
    );
    out.put(
      'coAppInd',
      parties('coAppInd', opportunityId, 'Co-Applicant', 'Individual', stage)
    );
    out.put(
      'guarantorInd',
      parties('guarantorInd', opportunityId, 'Guarantor', 'Individual', stage)
    );

    // ---- collaterals (Credit_Facility__c -> Security__c, flattened) ------------------------
    List<Object> coll = new List<Object>();
    for (
      SObject s : query(
        'Security__c',
        new List<String>{
          'Id',
          'Credit_Facility__r.Name',
          'Securities__r.Owner_name__c',
          'Securities__r.Other_Property_Owners__c',
          'Securities__r.property_Address__c',
          'Securities__r.Nature_of_Property__c',
          'Securities__r.Estimated_Market_Value__c',
          'Securities__r.Area_of_Property__c',
          'Securities__r.Usage_of_Property__c'
        },
        'Credit_Facility__r.Credit_Application__c = :p0',
        opportunityId,
        'ORDER BY Credit_Facility__r.Name, CreatedDate'
      )
    ) {
      coll.add(
        upper(
          'collaterals',
          new Map<String, Object>{
            'facilityName' => str(s, 'Credit_Facility__r.Name'),
            'ownerName' => na(str(s, 'Securities__r.Owner_name__c')),
            'otherPropertyOwners' => na(
              str(s, 'Securities__r.Other_Property_Owners__c')
            ),
            'propertyAddress' => na(
              str(s, 'Securities__r.property_Address__c')
            ),
            'natureOfProperty' => na(
              str(s, 'Securities__r.Nature_of_Property__c')
            ),
            'estimatedMarketValue' => na(
              inr(str(s, 'Securities__r.Estimated_Market_Value__c'))
            ),
            'areaOfProperty' => na(str(s, 'Securities__r.Area_of_Property__c')),
            'usageOfProperty' => na(
              str(s, 'Securities__r.Usage_of_Property__c')
            )
          }
        )
      );
    }
    out.put('collaterals', coll);

    // ---- signature block (CMQ-0159) --------------------------------------------------------
    List<Object> sig = new List<Object>();
    for (
      SObject g : query(
        'Guarantor_Co_Applicant__c',
        new List<String>{
          'Id',
          'Customer__r.Name',
          'Customer__r.Name_as_per_Aadhar__c'
        },
        'Credit_Application__c = :p0 AND RecordType.Name IN (\'Guarantor\', \'Co-Applicant\')',
        opportunityId,
        'ORDER BY CreatedDate'
      )
    ) {
      String aadharName = str(g, 'Customer__r.Name_as_per_Aadhar__c');
      sig.add(
        new Map<String, Object>{
          'displayName' => String.isNotBlank(aadharName)
            ? aadharName
            : str(g, 'Customer__r.Name')
        }
      );
    }
    out.put('guaCoApp', sig);

    // ---- photo slots: X360ID.coAppInd1..20 / guarantorInd1..20 (one row each) + X360ID.coAppIndPhoto1..20 ----
    for (String sec : new List<String>{ 'coAppInd', 'guarantorInd' }) {
      List<Object> rows = (List<Object>) out.get(sec);
      for (Integer k = 1; k <= PHOTO_SLOTS; k++) {
        List<Object> slot = new List<Object>();
        String ph = '';
        if (rows != null && rows.size() >= k) {
          slot.add(rows[k - 1]);
          ph = (String) ((Map<String, Object>) rows[k - 1]).get('photoUrl');
        }
        out.put(sec + k, slot);
        out.put(sec + 'Photo' + k, ph == null ? '' : ph);
      }
    }

    if (!skippedFields.isEmpty()) {
      System.debug(
        LoggingLevel.WARN,
        'LAPAppFormEntityDataSet skipped fields not in org: ' + skippedFields
      );
    }
    return out;
  }

  // ------------------------------------------------------------------------------------------
  private static List<Object> parties(
    String key,
    Id oppId,
    String recordType,
    String customerType,
    String stage
  ) {
    Boolean corp = customerType == 'Entity';
    List<String> f = new List<String>{
      'Id',
      'Name',
      'Name__c',
      'Relationship_With_Applicant__c',
      'Total_Aggregate_Exposures__c',
      'Next_Renewal_Date__c',
      'Legal_Entity_Identifier__c',
      'Director_Identification_Number__c',
      'Customer__r.Name',
      'Customer__r.Organization_constitution__c',
      'Customer__r.Registration_Status__c',
      'Customer__r.Date_of_Incorporation__c',
      'Customer__r.Registration_No__c',
      'Customer__r.Business_Vintage_Years__c',
      'Customer__r.Partnership_Registration_No__c',
      'Customer__r.Nature_of_business__c',
      'Customer__r.Contact_Person_Email__c',
      'Customer__r.Collateral_Owner__c',
      'Customer__r.Contact_Person_Name__c',
      'Customer__r.Contact_Person_Position__c',
      'Customer__r.Contact_Person_Mobile__c',
      'Customer__r.Phone_Number_Masked__c',
      'Customer__r.Alternate_Phone_Number__c',
      'Customer__r.Udyam_Registration_Number__c',
      'Customer__r.TAN_Number__c',
      'Customer__r.CKYC_No__c',
      'Customer__r.GSTIN__c',
      'Customer__r.PAN__c',
      'Customer__r.PAN__pc',
      'Customer__r.Residential_Status__c',
      'Customer__r.Father_s_Name__pc',
      'Customer__r.Mother_Maiden_Name__c',
      'Customer__r.OVDAddress__c',
      'Customer__r.OVDPinCode__c',
      'Customer__r.Preferred_Communication__c',
      'Customer__r.DOB__c',
      'Customer__r.Gender__c',
      'Customer__r.Voter_Id_No__pc',
      'Customer__r.Aadhar_Number_LMS__c',
      'Customer__r.PEP_Politically_Exposed_Person__c',
      'Customer__r.ExpiryDate__pc',
      'Customer__r.Passport_No__pc',
      'Customer__r.DL_Expiry_Date__pc',
      'Customer__r.DL_No__pc',
      'Customer__r.PersonMobilePhone',
      'Customer__r.PersonEmail',
      'Customer__r.Differently_Abled_Status__c',
      'Customer__r.UDID_Number__c',
      'Customer__r.Salutation',
      'Customer__r.Salutation_Remarks__c',
      'Customer__r.Customer_Photo_URL__c',
      'Customer__r.Phone',
      'Customer__c',
      'Customer__r.Preferred_Communication_Address__c'
    };
    String partyWhere =
      'Credit_Application__c = :p0 AND RecordType.Name = \'' +
      recordType +
      '\' AND Customer__r.Type__c = \'' +
      customerType +
      '\'';
    List<SObject> rows = query(
      'Guarantor_Co_Applicant__c',
      f,
      partyWhere,
      oppId,
      'ORDER BY CreatedDate'
    );

    // addresses: Address__c children of the guarantor row (Conga Addresses__r subqueries)
    Map<Id, List<SObject>> addrByParty = new Map<Id, List<SObject>>();
    Set<Id> ids = new Map<Id, SObject>(rows).keySet();
    if (!ids.isEmpty()) {
      String parentField = addressParentField();
      if (parentField != null) {
        List<String> af = new List<String>{
          'Id',
          parentField,
          'Address__c',
          'Address_Type__c',
          'City__c',
          'State__c',
          'Pin__c',
          'Landmark__c',
          'STD_Code__c',
          'Tel__c',
          'Property_Type__c',
          'Stay_Duration_at_City_Year__c',
          'Duration_at_address__c',
          'IsPrimary__c'
        };
        String aw = corp
          ? parentField +
            ' IN :p0 AND Address_Type__c IN (\'Registered Address\', \'Office Address\')'
          : parentField + ' IN :p0 AND IsPrimary__c = true';
        for (
          SObject a : query(
            'Address__c',
            af,
            aw,
            ids,
            corp ? 'ORDER BY Address_Type__c DESC' : 'ORDER BY CreatedDate'
          )
        ) {
          Id pid = (Id) a.get(parentField);
          if (!addrByParty.containsKey(pid))
            addrByParty.put(pid, new List<SObject>());
          addrByParty.get(pid).add(a);
        }
      }
    }

    Set<Id> custIds = new Set<Id>();
    for (SObject g : rows) {
      if (g.get('Customer__c') != null)
        custIds.add((Id) g.get('Customer__c'));
    }
    Map<Id, List<SObject>> custAddrMap = addressesByCustomer(custIds);

    List<Object> out = new List<Object>();
    Integer n = 0;
    for (SObject g : rows) {
      n++;
      Map<String, Object> m = new Map<String, Object>();
      m.put('rowNumber', String.valueOf(n));
      m.put('name', na(str(g, 'Customer__r.Name')));
      m.put('gcaName', na(str(g, 'Name__c'))); // Conga GUARANTOR_CO_APPLICANT_NAME (Individual Guarantor) = Name__c (person); Name is the auto-number ID
      m.put(
        'relationshipWithApplicant',
        na(str(g, 'Relationship_With_Applicant__c'))
      );
      m.put(
        'totalAggregateExposures',
        na(str(g, 'Total_Aggregate_Exposures__c'))
      );
      m.put('nextRenewalDate', na(dateStr(g, 'Next_Renewal_Date__c')));
      m.put('legalEntityIdentifier', na(str(g, 'Legal_Entity_Identifier__c')));
      m.put('din', na(str(g, 'Director_Identification_Number__c')));
      m.put(
        'constitution',
        na(str(g, 'Customer__r.Organization_constitution__c'))
      );
      m.put(
        'registrationStatus',
        na(str(g, 'Customer__r.Registration_Status__c'))
      );
      m.put(
        'dateOfIncorporation',
        na(dateStr(g, 'Customer__r.Date_of_Incorporation__c'))
      );
      m.put('registrationNo', na(str(g, 'Customer__r.Registration_No__c')));
      m.put(
        'businessVintageYears',
        na(str(g, 'Customer__r.Business_Vintage_Years__c'))
      );
      m.put(
        'partnershipRegistrationNo',
        na(str(g, 'Customer__r.Partnership_Registration_No__c'))
      );
      m.put(
        'natureOfBusiness',
        na(str(g, 'Customer__r.Nature_of_business__c'))
      );
      m.put(
        'contactPersonEmail',
        na(str(g, 'Customer__r.Contact_Person_Email__c'))
      );
      m.put('collateralOwner', na(str(g, 'Customer__r.Collateral_Owner__c')));
      m.put(
        'contactPersonName',
        na(str(g, 'Customer__r.Contact_Person_Name__c'))
      );
      m.put(
        'contactPersonPosition',
        na(str(g, 'Customer__r.Contact_Person_Position__c'))
      );
      m.put(
        'contactPersonMobile',
        str(g, 'Customer__r.Contact_Person_Mobile__c')
      );
      // key name kept for the template; value is now the UNMASKED mobile (Hero, 2026-11-29)
      m.put(
        'phoneNumberMasked',
        na(
          firstNonBlank(
            str(g, 'Customer__r.PersonMobilePhone'),
            str(g, 'Customer__r.Phone')
          )
        )
      );
      m.put(
        'alternatePhoneNumber',
        na(str(g, 'Customer__r.Alternate_Phone_Number__c'))
      );
      m.put(
        'udyamRegistrationNumber',
        na(str(g, 'Customer__r.Udyam_Registration_Number__c'))
      );
      m.put('tanNumber', na(str(g, 'Customer__r.TAN_Number__c')));
      m.put(
        'residentialStatus',
        na(str(g, 'Customer__r.Residential_Status__c'))
      );
      m.put('fatherName', na(str(g, 'Customer__r.Father_s_Name__pc')));
      m.put(
        'motherMaidenName',
        na(str(g, 'Customer__r.Mother_Maiden_Name__c'))
      );
      m.put('ovdAddress', na(str(g, 'Customer__r.OVDAddress__c')));
      m.put('ovdPincode', na(str(g, 'Customer__r.OVDPinCode__c')));
      m.put(
        'preferredCommunication',
        na(str(g, 'Customer__r.Preferred_Communication__c'))
      );
      m.put('dob', na(dateStr(g, 'Customer__r.DOB__c')));
      m.put('gender', na(str(g, 'Customer__r.Gender__c')));
      m.put('pep', na(str(g, 'Customer__r.PEP_Politically_Exposed_Person__c')));
      m.put('passportExpiry', na(dateStr(g, 'Customer__r.ExpiryDate__pc')));
      m.put('dlExpiry', na(dateStr(g, 'Customer__r.DL_Expiry_Date__pc')));
      m.put('personMobilePhone', str(g, 'Customer__r.PersonMobilePhone'));
      m.put('personEmail', na(str(g, 'Customer__r.PersonEmail')));
      m.put(
        'differentlyAbledStatus',
        na(str(g, 'Customer__r.Differently_Abled_Status__c'))
      );

      // Conga IFs ------------------------------------------------------------------------
      String panInd = firstNonBlank(
        str(g, 'Customer__r.PAN__pc'),
        str(g, 'Customer__r.PAN__c')
      ); // Conga CUSTOMER_PAN__R
      m.put('ckycNoOrNA', orNA(str(g, 'Customer__r.CKYC_No__c')));
      m.put('gstinOrNA', orNA(str(g, 'Customer__r.GSTIN__c')));
      m.put('panOrNA', orNA(str(g, 'Customer__r.PAN__c')));
      m.put('panIndividualOrNA', orNA(panInd));
      m.put('voterIdOrNA', orNA(str(g, 'Customer__r.Voter_Id_No__pc')));
      m.put('aadhaarOrNA', orNA(str(g, 'Customer__r.Aadhar_Number_LMS__c')));
      m.put('passportNoOrNA', orNA(str(g, 'Customer__r.Passport_No__pc')));
      m.put('dlNoOrNA', orNA(str(g, 'Customer__r.DL_No__pc')));
      m.put(
        'alternatePhoneOrNA',
        orNA(str(g, 'Customer__r.Alternate_Phone_Number__c'))
      );
      // Corporate rows only (Individual rows use {phoneNumberMasked}: Conga's IF there was broken and always masked)
      // Corporate rows: contact person's mobile, unmasked (Hero, 2026-11-29); Phone as fallback
      m.put(
        'mobileDisplay',
        na(
          firstNonBlank(
            str(g, 'Customer__r.Contact_Person_Mobile__c'),
            str(g, 'Customer__r.Phone')
          )
        )
      );
      String sal = str(g, 'Customer__r.Salutation');
      m.put(
        'salutationDisplay',
        na(
          sal == 'Other'
            ? str(g, 'Customer__r.Salutation_Remarks__c')
            : sal.toUpperCase()
        )
      );
      String photo = photoByPerson.containsKey(g.Id)
        ? photoByPerson.get(g.Id)
        : livePhotoUrl(str(g, 'Customer__r.Customer_Photo_URL__c'));
      m.put('photoUrl', photo);
      m.put(
        'photoPlaceholder',
        String.isBlank(photo) ? 'Paste Customer Photograph here' : ''
      );
      m.put(
        'udidIfDisabled',
        na(
          str(g, 'Customer__r.Differently_Abled_Status__c') == 'Yes'
            ? str(g, 'Customer__r.UDID_Number__c')
            : ''
        )
      );

      List<SObject> addrs = addrByParty.containsKey(g.Id)
        ? addrByParty.get(g.Id)
        : new List<SObject>();
      if (corp) {
        m.put('addresses', addressRows(key, addrs));
        // Hero, 2026-11-29: always three blocks (Registered / Correspondence-Permanent / Current Office) from the
        // company's own Address__c records (the Guarantor_Co_Applicant__c link on Address__c was only set by
        // Conga's button just before generation).
        Id corpCust = (Id) g.get('Customer__c');
        List<SObject> ca = corpCust == null ? null : custAddrMap.get(corpCust);
        putAddressBlock(m, 'reg', registeredAddress(ca), false);
        putAddressBlock(
          m,
          'perm',
          pickTypeOnly(ca, 'Permanent Address'),
          false
        );
        putAddressBlock(m, 'off', officeAddress(ca), true);
      } else {
        SObject a = addrs.isEmpty() ? null : addrs[0];
        m.put('addrPin', na(a == null ? '' : str(a, 'Pin__c')));
        m.put('addrLandmark', na(a == null ? '' : str(a, 'Landmark__c')));
        m.put(
          'addrStayYears',
          na(a == null ? '' : str(a, 'Stay_Duration_at_City_Year__c'))
        );
        m.put(
          'addrDuration',
          na(a == null ? '' : str(a, 'Duration_at_address__c'))
        );
        // Hero, 2026-11-29: addresses from the customer's own Address__c records, pin in the Pin box
        Id custId = (Id) g.get('Customer__c');
        List<SObject> custAddrs = custId == null
          ? null
          : custAddrMap.get(custId);
        SObject ovdA = pickAddress(custAddrs, 'As Per OVD');
        SObject commA = pickAddress(
          custAddrs,
          str(g, 'Customer__r.Preferred_Communication_Address__c')
        );
        if (ovdA != null) {
          m.put('ovdAddress', na(cleanAddress(ovdA)));
          m.put('ovdPincode', na(str(ovdA, 'Pin__c')));
        }
        if (commA != null) {
          m.put('preferredCommunication', na(cleanAddress(commA)));
          m.put('addrPin', na(str(commA, 'Pin__c')));
          m.put('addrLandmark', na(cleanLandmark(str(commA, 'Landmark__c'))));
        } else {
          m.put(
            'addrLandmark',
            na(cleanLandmark((String) m.get('addrLandmark')))
          );
        }
      }
      out.add(upper(key, m));
    }
    return out;
  }

  private static List<Object> addressRows(String key, List<SObject> rows) {
    List<Object> out = new List<Object>();
    for (SObject a : rows) {
      String type = str(a, 'Address_Type__c');
      String rented = str(a, 'Property_Type__c') == 'Rented' ? TICK : BOX;
      String owned = str(a, 'Property_Type__c') == 'Owned' ? TICK : BOX;
      out.add(
        upper(
          key,
          new Map<String, Object>{
            'address' => na(str(a, 'Address__c')),
            'addressType' => type,
            'landmark' => na(str(a, 'Landmark__c')),
            'city' => na(str(a, 'City__c')),
            'pin' => na(str(a, 'Pin__c')),
            'state' => na(str(a, 'State__c')),
            'tel' => na(str(a, 'Tel__c')),
            'stdCode' => na(str(a, 'STD_Code__c')),
            'digiKycActualAddress' => na(str(a, 'DigiKYC_Actual_Address__c')),
            'rentedBox' => rented,
            'ownedBox' => owned,
            'currentPrefix' => type == 'Office Address' ? 'Current ' : '',
            'correspondencePrefix' => type == 'Permanent Address'
              ? 'Correspondence/'
              : '',
            'propertyTypeIfNotOffice' => type != 'Office Address'
              ? ' Rented ' + rented + '    Owned ' + owned
              : ''
          }
        )
      );
    }
    return out;
  }

  // ---- helpers -----------------------------------------------------------------------------
  /** Lookup on Address__c that points at Guarantor_Co_Applicant__c (the Conga Addresses__r relationship). */
  private static String addressParentField() {
    Schema.DescribeSObjectResult d = Schema.getGlobalDescribe()
      .get('Guarantor_Co_Applicant__c')
      .getDescribe();
    for (Schema.ChildRelationship cr : d.getChildRelationships()) {
      if (
        String.valueOf(cr.getChildSObject()) == 'Address__c' &&
        cr.getRelationshipName() == 'Addresses__r'
      ) {
        return String.valueOf(cr.getField());
      }
    }
    return null;
  }

  /** Dynamic SOQL that keeps only fields existing in this org. :p0 binds the given value. */
  private static List<SObject> query(
    String obj,
    List<String> fields,
    String whereClause,
    Object p0,
    String tail
  ) {
    List<String> ok = new List<String>();
    for (String f : fields) {
      if (fieldExists(obj, f))
        ok.add(f);
      else
        skippedFields.add(obj + '.' + f);
    }
    if (p0 == null)
      return new List<SObject>();
    // The describe pre-check above lets some missing parent fields through in this org
    // (e.g. Customer__r.Partnership_Registration_No__c), so also drop any column the query
    // itself rejects and retry. A bad field in the WHERE clause is not in 'ok' and still throws.
    Pattern noSuchColumn = Pattern.compile('No such column \'([^\']+)\'');
    while (true) {
      String soql =
        'SELECT ' +
        String.join(ok, ', ') +
        ' FROM ' +
        obj +
        ' WHERE ' +
        whereClause +
        (tail == null ? '' : ' ' + tail);
      try {
        return Database.queryWithBinds(
          soql,
          new Map<String, Object>{ 'p0' => p0 },
          AccessLevel.USER_MODE
        );
      } catch (QueryException e) {
        Matcher mt = noSuchColumn.matcher(e.getMessage());
        if (!mt.find())
          throw e;
        String col = mt.group(1).toLowerCase();
        List<String> keep = new List<String>();
        for (String f : ok) {
          String last = f.substringAfterLast('.');
          if ((String.isBlank(last) ? f : last).toLowerCase() == col)
            skippedFields.add(obj + '.' + f);
          else
            keep.add(f);
        }
        if (keep.size() == ok.size() || keep.isEmpty())
          throw e;
        ok = keep;
      }
    }
    return null;
  }

  private static Boolean fieldExists(String obj, String path) {
    Schema.SObjectType t = Schema.getGlobalDescribe().get(obj);
    if (t == null)
      return false;
    List<String> parts = path.split('\\.');
    for (Integer i = 0; i < parts.size(); i++) {
      Map<String, Schema.SObjectField> fm = t.getDescribe().fields.getMap();
      if (i == parts.size() - 1)
        return fm.containsKey(parts[i].toLowerCase());
      String rel = parts[i];
      Schema.SObjectType next = null;
      for (Schema.SObjectField sf : fm.values()) {
        Schema.DescribeFieldResult dr = sf.getDescribe();
        if (
          dr.getRelationshipName() != null &&
          dr.getRelationshipName().equalsIgnoreCase(rel) &&
          !dr.getReferenceTo().isEmpty()
        ) {
          next = dr.getReferenceTo()[0];
          break;
        }
      }
      if (next == null)
        return false;
      t = next;
    }
    return false;
  }

  private static Object val(SObject r, String path) {
    if (r == null)
      return null;
    List<String> parts = path.split('\\.');
    SObject cur = r;
    for (Integer i = 0; i < parts.size() - 1; i++) {
      try {
        cur = cur.getSObject(parts[i]);
      } catch (Exception e) {
        return null;
      }
      if (cur == null)
        return null;
    }
    try {
      return cur.get(parts[parts.size() - 1]);
    } catch (Exception e) {
      return null;
    }
  }

  private static String str(SObject r, String path) {
    Object o = val(r, path);
    return o == null ? '' : String.valueOf(o);
  }

  private static String dateStr(SObject r, String path) {
    Object o = val(r, path);
    if (o instanceof Date) {
      Date d = (Date) o;
      return Datetime.newInstance(d.year(), d.month(), d.day())
        .format(DATE_FMT);
    }
    if (o instanceof Datetime)
      return ((Datetime) o).format(DATE_FMT);
    return o == null ? '' : String.valueOf(o);
  }

  private static String orNA(String s) {
    return String.isBlank(s) ? 'NA' : s;
  }

  /** Display value: 'NA' when null/blank, otherwise the value unchanged. */
  @TestVisible
  private static String na(Object v) {
    String s = v == null ? '' : String.valueOf(v);
    return String.isBlank(s) ? 'NA' : s;
  }

  /** Current Address__c records per customer (Account). */
  private static Map<Id, List<SObject>> addressesByCustomer(
    Set<Id> customerIds
  ) {
    Map<Id, List<SObject>> res = new Map<Id, List<SObject>>();
    for (Id c : customerIds)
      res.put(c, new List<SObject>());
    if (customerIds.isEmpty())
      return res;
    for (
      SObject a : query(
        'Address__c',
        new List<String>{
          'Id',
          'Customer__c',
          'Address_Type__c',
          'IsPrimary__c',
          'Address__c',
          'AddressLine2__c',
          'AddressLine3__c',
          'City__c',
          'State__c',
          'Pin__c',
          'Landmark__c',
          'STD_Code__c',
          'Tel__c',
          'Property_Type__c',
          'Registered_Address__c'
        },
        'Customer__c IN :p0 AND Current__c = true',
        customerIds,
        'ORDER BY LastModifiedDate DESC'
      )
    ) {
      Id c = (Id) a.get('Customer__c');
      if (res.containsKey(c))
        res.get(c).add(a);
    }
    return res;
  }

  private static SObject pickTypeOnly(List<SObject> addrs, String addrType) {
    if (addrs == null)
      return null;
    for (SObject a : addrs)
      if (str(a, 'Address_Type__c') == addrType)
        return a;
    return null;
  }

  private static SObject registeredAddress(List<SObject> addrs) {
    SObject r = pickTypeOnly(addrs, 'Registered Address');
    if (r != null || addrs == null)
      return r;
    for (SObject a : addrs)
      if (
        str(a, 'Address_Type__c') == 'Office Address' &&
        a.get('Registered_Address__c') == true
      )
        return a;
    return null;
  }

  private static SObject officeAddress(List<SObject> addrs) {
    if (addrs == null)
      return null;
    for (SObject a : addrs)
      if (
        str(a, 'Address_Type__c') == 'Office Address' &&
        a.get('IsPrimary__c') == true
      )
        return a;
    return pickTypeOnly(addrs, 'Office Address');
  }

  /** <pfx>Address/City/State/Pin/Landmark/StdCode/Tel/PropertyType (Conga \* Upper on address, city, state). */
  private static void putAddressBlock(
    Map<String, Object> m,
    String pfx,
    SObject a,
    Boolean office
  ) {
    String rented = (a != null &&
      str(a, 'Property_Type__c') == 'Rented')
      ? TICK
      : BOX;
    String owned = (a != null &&
      str(a, 'Property_Type__c') == 'Owned')
      ? TICK
      : BOX;
    m.put(pfx + 'Address', na(a == null ? '' : addressLine(a).toUpperCase()));
    m.put(pfx + 'City', na(a == null ? '' : str(a, 'City__c').toUpperCase()));
    m.put(pfx + 'State', na(a == null ? '' : str(a, 'State__c').toUpperCase()));
    m.put(pfx + 'Pin', na(a == null ? '' : str(a, 'Pin__c')));
    m.put(
      pfx + 'Landmark',
      na(a == null ? '' : cleanLandmark(str(a, 'Landmark__c')).toUpperCase())
    );
    m.put(pfx + 'StdCode', na(a == null ? '' : str(a, 'STD_Code__c')));
    m.put(pfx + 'Tel', na(a == null ? '' : str(a, 'Tel__c')));
    m.put(
      pfx + 'PropertyType',
      office ? '' : ' Rented ' + rented + '    Owned ' + owned
    );
  }

  /** Address text only (city, state and pin have their own boxes): drops the pin, INDIA, empty and repeated parts. */
  private static String addressLine(SObject a) {
    String pin = str(a, 'Pin__c').trim();
    String city = str(a, 'City__c').trim().toUpperCase(),
      state = str(a, 'State__c').trim().toUpperCase();
    String raw = String.join(
      new List<String>{
        str(a, 'Address__c'),
        str(a, 'AddressLine2__c'),
        str(a, 'AddressLine3__c')
      },
      ', '
    );
    List<String> parts = new List<String>();
    Set<String> seen = new Set<String>();
    for (String seg : raw.split(',')) {
      String t = seg.trim();
      if (String.isNotBlank(pin))
        t = t.replace(pin, '').trim();
      t = t.normalizeSpace();
      String k = t.toUpperCase();
      if (
        String.isBlank(t) ||
        k == 'INDIA' ||
        k == 'NA' ||
        k == city ||
        k == state ||
        seen.contains(k)
      )
        continue;
      seen.add(k);
      parts.add(t);
    }
    return String.join(parts, ', ');
  }

  /** Address of the given type; for a blank/unknown type the primary address. */
  private static SObject pickAddress(List<SObject> addrs, String addrType) {
    if (addrs == null || addrs.isEmpty())
      return null;
    if (String.isNotBlank(addrType)) {
      for (SObject a : addrs)
        if (str(a, 'Address_Type__c') == addrType)
          return a;
    }
    for (SObject a : addrs)
      if (a.get('IsPrimary__c') == true)
        return a;
    return null;
  }

  /**
   * One clean line: address text + city + state.  Removes the pin (it has its own box), "INDIA", empty and repeated
   * comma parts; city/state are added only when the address text does not already contain them.
   */
  @TestVisible
  private static String cleanAddress(SObject a) {
    if (a == null)
      return '';
    String pin = str(a, 'Pin__c').trim();
    String city = str(a, 'City__c').trim(), state = str(a, 'State__c').trim();
    String raw = String.join(
      new List<String>{
        str(a, 'Address__c'),
        str(a, 'AddressLine2__c'),
        str(a, 'AddressLine3__c')
      },
      ', '
    );
    List<String> parts = new List<String>();
    Set<String> seen = new Set<String>();
    for (String seg : raw.split(',')) {
      String t = seg.trim();
      if (String.isNotBlank(pin))
        t = t.replace(pin, '').trim();
      t = t.normalizeSpace();
      String key = t.toUpperCase();
      if (
        String.isBlank(t) ||
        key == 'INDIA' ||
        key == 'NA' ||
        seen.contains(key)
      )
        continue;
      if (key == state.toUpperCase())
        continue; // state goes last
      seen.add(key);
      parts.add(t);
    }
    if (String.isNotBlank(city) && !seen.contains(city.toUpperCase()))
      parts.add(city);
    if (String.isNotBlank(state))
      parts.add(state);
    return String.join(parts, ', ');
  }

  /** ", , NA" -> "NA" */
  private static String cleanLandmark(String lm) {
    if (lm == null)
      return '';
    List<String> parts = new List<String>();
    for (String seg : lm.split(','))
      if (String.isNotBlank(seg))
        parts.add(seg.trim());
    return String.join(parts, ', ');
  }

  /**
   * Newest uploaded customer photo per person on this loan (Document__c "Customer photograph", any DocType spelling:
   * 'Customer photograph', 'Individual-Customer photograph', 'Policy-Customer photograph'), images only, link still valid.
   */
  private static void loadPhotos(Id opportunityId) {
    photoByPerson = new Map<Id, String>();
    if (opportunityId == null)
      return;
    try {
      for (
        SObject f : Database.queryWithBinds(
          'SELECT NEILON__File_Presigned_URL__c, NEILON__Extension__c, Document__r.Applicant__c, ' +
            'Document__r.CoApplicant__c, Document__r.Guarantor__c FROM NEILON__File__c ' +
            'WHERE NEILON__Opportunity__c = :p0 AND Document__r.Name = \'Customer photograph\' ORDER BY CreatedDate DESC',
          new Map<String, Object>{ 'p0' => opportunityId },
          AccessLevel.USER_MODE
        )
      ) {
        String ext = str(f, 'NEILON__Extension__c')
          .toLowerCase()
          .removeStart('.');
        if (!new Set<String>{ 'jpg', 'jpeg', 'png' }.contains(ext))
          continue;
        String url = livePhotoUrl(str(f, 'NEILON__File_Presigned_URL__c'));
        if (String.isBlank(url))
          continue;
        for (
          String fld : new List<String>{
            'Document__r.Applicant__c',
            'Document__r.CoApplicant__c',
            'Document__r.Guarantor__c'
          }
        ) {
          String who = str(f, fld);
          if (String.isNotBlank(who) && !photoByPerson.containsKey((Id) who))
            photoByPerson.put((Id) who, url);
        }
      }
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'LAPAppFormEntityDataSet photos skipped: ' + e.getMessage()
      );
    }
  }

  /**
   * Customer_Photo_URL__c holds an S3 pre-signed link (X-Amz-Date + X-Amz-Expires, 7 days) refreshed by a nightly job.
   * An expired link would make the image fetch fail, so it is only passed on while still valid (5 min margin);
   * otherwise '' and the template prints Conga's "Paste Customer Photograph here" label instead.
   */
  @TestVisible
  private static String livePhotoUrl(String url) {
    if (String.isBlank(url) || !url.startsWithIgnoreCase('http'))
      return '';
    String amzDate = url.substringAfter('X-Amz-Date=').substringBefore('&');
    String expires = url.substringAfter('X-Amz-Expires=').substringBefore('&');
    if (
      String.isBlank(amzDate) ||
      amzDate.length() < 15 ||
      !expires.isNumeric()
    )
      return url; // not pre-signed
    try {
      Datetime signed = Datetime.newInstanceGmt(
        Integer.valueOf(amzDate.substring(0, 4)),
        Integer.valueOf(amzDate.substring(4, 6)),
        Integer.valueOf(amzDate.substring(6, 8)),
        Integer.valueOf(amzDate.substring(9, 11)),
        Integer.valueOf(amzDate.substring(11, 13)),
        Integer.valueOf(amzDate.substring(13, 15))
      );
      return signed.addSeconds(Integer.valueOf(expires) - 300) > Datetime.now()
        ? url
        : '';
    } catch (Exception e) {
      return '';
    }
  }

  /** Conga renders a date MERGEFIELD without \@ switch as 'dd-MM-yyyy 00:00:00'; the value boxes show one line, i.e. 'dd-MM-yyyy'. */
  private static String congaDate(SObject r, String path) {
    Object o = val(r, path);
    if (o instanceof Date) {
      Date d = (Date) o;
      return Datetime.newInstance(d.year(), d.month(), d.day())
        .format('dd-MM-yyyy'); // Conga adds ' 00:00:00', which its 1-line box clips; visible result = date
    }
    if (o instanceof Datetime)
      return ((Datetime) o).format('dd-MM-yyyy HH:mm:ss');
    return o == null ? '' : String.valueOf(o);
  }

  /** Indian digit grouping as Conga renders amounts: 2500000 -> 25,00,000 ; 30000000 -> 3,00,00,000. */
  @TestVisible
  private static String inr(String s) {
    if (String.isBlank(s))
      return s;
    String v = s.trim();
    Boolean neg = v.startsWith('-');
    if (neg)
      v = v.substring(1);
    String intPart = v.contains('.') ? v.substringBefore('.') : v;
    String dec = v.contains('.') ? v.substringAfter('.') : '';
    if (!intPart.isNumeric())
      return s;
    if (dec.replace('0', '') == '')
      dec = '';
    String out = intPart;
    if (intPart.length() > 3) {
      String head = intPart.substring(0, intPart.length() - 3);
      String tail = intPart.substring(intPart.length() - 3);
      List<String> rev = new List<String>(); // groups of two, right to left
      while (head.length() > 2) {
        rev.add(head.substring(head.length() - 2));
        head = head.substring(0, head.length() - 2);
      }
      if (head.length() > 0)
        rev.add(head);
      List<String> groups = new List<String>();
      for (Integer k = rev.size() - 1; k >= 0; k--)
        groups.add(rev[k]);
      out = String.join(groups, ',') + ',' + tail;
    }
    return (neg ? '-' : '') + out + (dec == '' ? '' : '.' + dec);
  }

  private static String firstNonBlank(String a, String b) {
    return String.isNotBlank(a) ? a : b;
  }

  private static Map<String, Object> upper(String key, Map<String, Object> m) {
    Set<String> u = UPPER.get(key);
    if (u == null)
      return m;
    for (String k : m.keySet()) {
      Object v = m.get(k);
      if (u.contains(k) && v instanceof String && ((String) v) != 'NA')
        m.put(k, ((String) v).toUpperCase());
    }
    return m;
  }
}
