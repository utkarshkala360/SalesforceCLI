@RestResource(urlMapping='/CallAnchorWebhooks/*')
global with sharing class CallAnchorWebService {
  // ---- Unknown caller handling ----
  // true : no Contact/Account/Prospect matches -> create a Prospects__c and log the Task on it.
  // false: no match -> 404 "unknown_caller", nothing is created.
  @TestVisible
  private static Boolean CREATE_PROSPECT_IF_NOT_FOUND = true;

  // Record type (DeveloperName) of auto-created Prospects. Blank = running user's default record type.
  private static final String PROSPECT_RECORD_TYPE = '';

  // Field values for auto-created Prospects. Status "Open" + a Lead Source pass every active
  // Prospects__c validation rule on insert ('CTI' is also exempt from PR_country_is_mandatory).
  // DonotRunClearbitOrChatter__c: a caller-only Prospect has no email, so Clearbit enrichment has nothing to work on.
  // Company__c: the flow "PR_CreateLeadFromProspect" copies every new Product Prospect to a standard Lead,
  // whose Company is required; the caller's company isn't known, so a placeholder is used.
  // Company must NEVER equal the Lead Source: the Lead process "Thank You message for JDF Demo Page"
  // texts the Lead's mobile (the caller) when Company = LeadSource.
  @TestVisible
  private static Map<String, Object> PROSPECT_DEFAULTS = new Map<String, Object>{
    'Status__c' => 'Open',
    'LeadSource__c' => 'CallAnchor',
    'Company__c' => 'Unknown',
    'DonotRunClearbitOrChatter__c' => true
  };

  private static final String CALL_SOURCE = 'Call Anchor';
  private static final String PAYLOAD_HEADER = '--- Call Anchor payload ---';

  global class CallResponse {
    global Boolean success;
    global String message;
    global Id taskId;
    global Id matchedRecordId;
  }

  global class CallPayload {
    public CallData call;
    public String event;
    public Object disposition;
    public Boolean hasRecording;
    public String rawBody; // request body as received, kept on the Task's Comments (Description)
  }

  global class CallData {
    public String id;
    public String callType;
    public String agentName;
    public String agentNumber;
    public Datetime startedAt;
    public String calleeName;
    public String calleePhone;
    public String recordingUrl;
    public String dispositionNote;
    public Integer durationSeconds;
    public String dispositionLabel;
    public Datetime dispositionScheduledAt;
  }

  @HttpPost
  global static void doPost() {
    RestResponse res = RestContext.response;
    res.addHeader('Content-Type', 'application/json');

    try {
      RestRequest req = RestContext.request;
      //check
      if (
        req == null ||
        req.requestBody == null ||
        req.requestBody.size() == 0
      ) {
        res.statusCode = 400;
        res.responseBody = Blob.valueOf('{"error":"Empty request body."}');
        return;
      }

      CallPayload payload;
      try {
        Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(
          req.requestBody.toString()
        );
        payload = new CallPayload();
        payload.event = (String) root.get('event');
        payload.hasRecording = (Boolean) root.get('hasRecording');
        Object callRaw = root.get('call');
        if (callRaw != null) {
          payload.call = (CallData) JSON.deserialize(
            JSON.serialize(callRaw),
            CallData.class
          );
        }
        payload.disposition = root.get('disposition');
        payload.rawBody = req.requestBody.toString();
      } catch (Exception parseEx) {
        res.statusCode = 400;
        res.responseBody = Blob.valueOf('{"error":"malformed payload"}');
        return;
      }

      if (payload.call == null || String.isBlank(payload.call.calleePhone)) {
        res.statusCode = 400;
        res.responseBody = Blob.valueOf('{"error":"PhoneNumber is required"}');
        return;
      }

      // Fewer than 10 digits would turn into a near-empty LIKE pattern and match a random record.
      if (lastTenDigits(payload.call.calleePhone) == null) {
        res.statusCode = 400;
        res.responseBody = Blob.valueOf(
          '{"error":"calleePhone must contain at least 10 digits"}'
        );
        return;
      }

      // ---- Look up the caller FIRST, before creating anything ----
      MatchResult match = findMatch(payload.call.calleePhone);

      if (!match.isKnown && !CREATE_PROSPECT_IF_NOT_FOUND) {
        // Unknown caller -> no Task and no Prospect is created
        res.statusCode = 404;
        res.responseBody = Blob.valueOf(
          '{"status":"unknown_caller","message":"No matching Contact or Prospects__c found. No Task created."}'
        );
        return;
      }

      // A new Prospect and its Task are saved together: if the Task fails, the Prospect is rolled back.
      Savepoint sp = Database.setSavepoint();
      Id newProspectId;

      if (!match.isKnown) {
        try {
          newProspectId = createProspect(payload.call);
        } catch (DmlException dmlEx) {
          Database.rollback(sp);
          System.debug(
            LoggingLevel.ERROR,
            'createProspect error: ' + dmlEx.getMessage()
          );
          res.statusCode = 500;
          res.responseBody = Blob.valueOf(
            JSON.serialize(
              new Map<String, Object>{
                'error' => 'Unknown caller: Prospect creation failed. ' +
                dmlEx.getDmlMessage(0)
              }
            )
          );
          return;
        }
        match.isKnown = true;
        match.whatId = newProspectId;
      }

      Task recordTask = buildTask(payload, match);

      if (recordTask != null) {
        res.statusCode = 200;
        res.responseBody = Blob.valueOf(successBody(recordTask.Id, match));
      } else {
        Database.rollback(sp);
        res.statusCode = 500;
        res.responseBody = Blob.valueOf(
          newProspectId != null
            ? '{"error":"Task creation failed, so the new Prospect was not kept. Check debug logs."}'
            : '{"error":"Known caller matched but Task creation failed. Check debug logs."}'
        );
      }
    } catch (Exception ex) {
      System.debug(
        LoggingLevel.ERROR,
        'doPost error: ' + ex.getMessage() + ' | ' + ex.getStackTraceString()
      );
      res.statusCode = 500;
      res.responseBody = Blob.valueOf(
        '{"error":"Internal error while processing payload"}'
      );
      return;
    }
  }

  // ---------- Helper to hold lookup result ----------
  global class MatchResult {
    public Boolean isKnown = false;
    public Id whoId;
    public Id whatId;
  }

  // Phones are saved in mixed formats ("+91 99202 13006", "+1 303-893-0552", "021-801-5000"),
  // so the 10 digits of the caller's number are usually NOT contiguous in the field and a plain
  // LIKE '%<10 digits>%' misses them. SOQL can't strip formatting, so each lookup fetches the
  // records whose phone contains the last 4 digits (contiguous in every format seen in the org)
  // and the full number is then compared on digits only, in Apex.
  private static final Integer SEARCH_HINT_DIGITS = 4;
  private static final Integer CANDIDATE_LIMIT = 2000;

  global static MatchResult findMatch(String rawPhone) {
    MatchResult result = new MatchResult();

    String cleanNumber = lastTenDigits(rawPhone);
    if (cleanNumber == null) {
      return result; // fewer than 10 digits -> never search
    }
    String phoneHint = '%' + cleanNumber.right(SEARCH_HINT_DIGITS) + '%';

    // ---- Step 1: Contact first -> means Prospect already converted ----
    for (Contact c : [
      SELECT Id, AccountId, Phone, MobilePhone
      FROM Contact
      WHERE Phone LIKE :phoneHint OR MobilePhone LIKE :phoneHint
      ORDER BY LastModifiedDate DESC
      LIMIT :CANDIDATE_LIMIT
    ]) {
      if (
        samePhone(cleanNumber, c.Phone) || samePhone(cleanNumber, c.MobilePhone)
      ) {
        result.isKnown = true;
        result.whoId = c.Id;
        result.whatId = c.AccountId; // may be null if no Account, that's fine, WhatId is optional
        return result;
      }
    }

    // ---- Step 1b: No Contact matched -> check if the number sits directly on an Account
    //      (covers Accounts created without a Contact, e.g. converted-but-no-contact case) ----
    for (Account a : [
      SELECT Id, Phone
      FROM Account
      WHERE Phone LIKE :phoneHint
      ORDER BY LastModifiedDate DESC
      LIMIT :CANDIDATE_LIMIT
    ]) {
      if (samePhone(cleanNumber, a.Phone)) {
        result.isKnown = true;
        result.whatId = a.Id;
        return result;
      }
    }

    // ---- Step 2: Not converted yet -> check Prospects__c ----
    // Secondary_Phone__c is searched too: some prospects only have the number there.
    // Mobile_Phone__c is encrypted and can't be filtered in SOQL, so it is not searched.
    for (Prospects__c p : [
      SELECT Id, Phone__c, MobilePhone__c, Secondary_Phone__c
      FROM Prospects__c
      WHERE
        Phone__c LIKE :phoneHint
        OR MobilePhone__c LIKE :phoneHint
        OR Secondary_Phone__c LIKE :phoneHint
      ORDER BY LastModifiedDate DESC
      LIMIT :CANDIDATE_LIMIT
    ]) {
      if (
        samePhone(cleanNumber, p.Phone__c) ||
        samePhone(cleanNumber, p.MobilePhone__c) ||
        samePhone(cleanNumber, p.Secondary_Phone__c)
      ) {
        result.isKnown = true;
        result.whatId = p.Id;
        return result;
      }
    }

    // Neither found -> stays isKnown = false
    return result;
  }

  // True when the stored phone, digits only, contains the caller's 10 digits.
  // "contains" (not "ends with") also catches values holding two numbers or an extension.
  @TestVisible
  private static Boolean samePhone(String tenDigits, String storedPhone) {
    if (String.isBlank(storedPhone)) {
      return false;
    }
    return storedPhone.replaceAll('[^0-9]', '').contains(tenDigits);
  }

  // Digits only, last 10. Returns null when there are fewer than 10 digits.
  @TestVisible
  private static String lastTenDigits(String rawPhone) {
    if (String.isBlank(rawPhone)) {
      return null;
    }
    String digits = rawPhone.replaceAll('[^0-9]', '');
    return digits.length() < 10 ? null : digits.right(10);
  }

  // Active User whose Phone or MobilePhone ends with the same 10 digits as call.agentNumber.
  // User phones are stored in mixed formats ("+91 97173 48629", "8587876263"), so they are
  // normalised in Apex instead of matched with LIKE. Most recently logged-in user wins on ties.
  @TestVisible
  private static Id findAgentUserId(String agentNumber) {
    String wanted = lastTenDigits(agentNumber);
    if (wanted == null) {
      return null;
    }
    for (User u : [
      SELECT Id, Phone, MobilePhone
      FROM User
      WHERE
        IsActive = TRUE
        AND UserType = 'Standard'
        AND (Phone != NULL
        OR MobilePhone != NULL)
      ORDER BY LastLoginDate DESC NULLS LAST
    ]) {
      if (
        lastTenDigits(u.MobilePhone) == wanted ||
        lastTenDigits(u.Phone) == wanted
      ) {
        return u.Id;
      }
    }
    System.debug(
      LoggingLevel.WARN,
      'No active User found for agentNumber ' + agentNumber
    );
    return null;
  }

  // Creates the Prospect for a caller no record matched. Name = callee name from Call Anchor, else the number.
  // The number is stored as Call Anchor sent it (e.g. "+919920213006"); findMatch compares digits only,
  // so the next call from it matches this Prospect. Owner = the calling agent when found; note that the
  // org's Prospect triggers (owner assignment / round robin) may still reassign it.
  @TestVisible
  private static Id createProspect(CallData callData) {
    String phone = callData.calleePhone.trim();

    Prospects__c p = new Prospects__c();
    p.Name = String.isNotBlank(callData.calleeName)
      ? callData.calleeName.trim().left(80)
      : phone.left(80);
    p.MobilePhone__c = phone.left(40);

    if (String.isNotBlank(PROSPECT_RECORD_TYPE)) {
      Schema.RecordTypeInfo rt = Schema.SObjectType.Prospects__c
        .getRecordTypeInfosByDeveloperName()
        .get(PROSPECT_RECORD_TYPE);
      if (rt != null) {
        p.RecordTypeId = rt.getRecordTypeId();
      }
    }

    Id agentUserId = findAgentUserId(callData.agentNumber);
    if (agentUserId != null) {
      p.OwnerId = agentUserId;
    }

    for (String field : PROSPECT_DEFAULTS.keySet()) {
      p.put(field, PROSPECT_DEFAULTS.get(field));
    }

    insert p;
    return p.Id;
  }

  global static Task buildTask(CallPayload payloadData, MatchResult match) {
    try {
      // ---- Build Task Subject as CallType/Disposition (BRD) ----
      String callType = payloadData.call.callType;
      String dispLabel = payloadData.call.dispositionLabel;
      String subject = String.isNotBlank(callType)
        ? callType +
          '/' +
          (String.isNotBlank(dispLabel) ? dispLabel : 'Unknown')
        : 'Call Log';

      Task t = new Task();
      if (match.whatId != null) {
        t.WhatId = match.whatId;
      }
      if (match.whoId != null) {
        t.WhoId = match.whoId;
      }
      t.Subject = subject.left(255);
      t.Status = 'Completed';
      Id agentUserId = findAgentUserId(payloadData.call.agentNumber);
      if (agentUserId != null) {
        t.OwnerId = agentUserId; // otherwise the integration user stays the owner
      }
      t.ActivityDate = payloadData.call.startedAt != null
        ? payloadData.call.startedAt.date()
        : Date.today();
      // No Call Anchor-specific Task fields: the call goes into the fields the org's CTI package (tdc_cti) already
      // uses, so CTI list views, reports and formulas (Activity Type, Recording Link, CALL Duration(in minutes)) work.
      // Values longer than the field are cut to the field length instead of failing the whole Task.
      t.tdc_cti__Call_Sid__c = left(payloadData.call.id, 50); // "Call Id"
      t.tdc_cti__Source__c = CALL_SOURCE; // tells Call Anchor calls apart from CTI calls (default "CTI CALL")
      t.tdc_cti__Call_Type__c = left(payloadData.call.callType, 15);
      t.tdc_cti__Disposition__c = left(payloadData.call.dispositionLabel, 255);
      t.CallDurationInSeconds = payloadData.call.durationSeconds;
      t.tdc_cti__Call_Duration__c = toMinutesSeconds(
        payloadData.call.durationSeconds
      );
      t.tdc_cti__Recording_URL__c = left(payloadData.call.recordingUrl, 255); // "Recording URL"
      t.Meeting_recording_link__c = left(payloadData.call.recordingUrl, 255); // clickable link, as in HR prod
      // From/To follow the call direction: the agent dials out on outgoing calls, the caller dials the agent on incoming ones.
      Boolean incoming = isIncoming(payloadData.call.callType);
      t.tdc_cti__Call_From__c = left(
        incoming ? payloadData.call.calleePhone : payloadData.call.agentNumber,
        40
      );
      t.tdc_cti__Called_Number__c = left(
        incoming ? payloadData.call.agentNumber : payloadData.call.calleePhone,
        40
      );

      // ---- Null-safe disposition.fields parsing (a disposition/fields value that isn't an object is ignored) ----
      Map<String, Object> fields = new Map<String, Object>();
      if (payloadData.disposition instanceof Map<String, Object>) {
        Object fieldsRaw = ((Map<String, Object>) payloadData.disposition)
          .get('fields');
        if (fieldsRaw instanceof Map<String, Object>) {
          fields = (Map<String, Object>) fieldsRaw;
        }
      }

      String note = toText(fields.get('note'));
      t.Description = buildComments(note, payloadData.rawBody);
      t.Outcome__c = left(toText(fields.get('outcome')), 255);
      t.Note__c = left(note, 255); // full note is kept in Description

      // ---- Meeting_Date_Time__c = disposition.fields['scheduled-at'] (unchanged behaviour) ----
      Object scheduledAtRaw = fields.get('scheduled-at');
      if (scheduledAtRaw != null) {
        String scheduledAtStr = String.valueOf(scheduledAtRaw);
        try {
          t.Meeting_Date_Time__c = (Datetime) JSON.deserialize(
            '"' + scheduledAtStr + '"',
            Datetime.class
          );
        } catch (Exception ex) {
          System.debug(
            LoggingLevel.WARN,
            'Could not parse scheduled-at: ' + scheduledAtStr
          );
        }
      }

      insert t;
      return t;
    } catch (Exception ex) {
      System.debug(
        LoggingLevel.ERROR,
        'buildTask error: ' + ex.getMessage() + ' | ' + ex.getStackTraceString()
      );
      return null;
    }
  }

  // Success response: {"taskId": <call Task Id>, "relatedIds": {"contactId", "accountId", "prospectId"}}.
  // Only taskId sits at the top level. All three relatedIds keys are always present (null when not linked) so
  // the shape is stable for the app. JSONGenerator keeps this key order; JSON.serialize(Map) does not.
  @TestVisible
  private static String successBody(Id taskId, MatchResult match) {
    Id contactId, accountId, prospectId;
    if (match != null) {
      if (
        match.whoId != null &&
        match.whoId.getSObjectType() == Contact.SObjectType
      ) {
        contactId = match.whoId;
      }
      if (match.whatId != null) {
        Schema.SObjectType whatType = match.whatId.getSObjectType();
        if (whatType == Account.SObjectType) {
          accountId = match.whatId;
        } else if (whatType == Prospects__c.SObjectType) {
          prospectId = match.whatId;
        }
      }
    }
    JSONGenerator gen = JSON.createGenerator(false);
    gen.writeStartObject();
    writeId(gen, 'taskId', taskId);
    gen.writeFieldName('relatedIds');
    gen.writeStartObject();
    writeId(gen, 'contactId', contactId);
    writeId(gen, 'accountId', accountId);
    writeId(gen, 'prospectId', prospectId);
    gen.writeEndObject();
    gen.writeEndObject();
    return gen.getAsString();
  }

  // writeObjectField(key, null) throws, so nulls are written with writeNullField.
  private static void writeId(JSONGenerator gen, String key, Id value) {
    if (value == null) {
      gen.writeNullField(key);
    } else {
      gen.writeStringField(key, value);
    }
  }

  // Comments (Description): the agent's note first, then the raw webhook payload for support/debugging.
  @TestVisible
  private static String buildComments(String note, String rawBody) {
    String comments = String.isNotBlank(note) ? note : '';
    if (String.isNotBlank(rawBody)) {
      comments +=
        (comments == '' ? '' : '\n\n') +
        PAYLOAD_HEADER +
        '\n' +
        rawBody;
    }
    return comments == '' ? null : comments.left(32000);
  }

  // tdc_cti__Call_Duration__c is text in MM:SS; the formula "CALL Duration(in minutes)" parses it that way.
  @TestVisible
  private static String toMinutesSeconds(Integer seconds) {
    if (seconds == null || seconds < 0) {
      return null;
    }
    Integer mins = seconds / 60;
    Integer secs = Math.mod(seconds, 60);
    return (mins < 10 ? '0' : '') + mins + ':' + (secs < 10 ? '0' : '') + secs;
  }

  // Call Anchor sends "Incoming"/"Outgoing"; "Inbound" is accepted too. Anything else counts as outgoing.
  @TestVisible
  private static Boolean isIncoming(String callType) {
    String ct = callType == null ? '' : callType.toLowerCase();
    return ct.startsWith('incoming') || ct.startsWith('inbound');
  }

  // Null-safe text value: numbers/booleans become text, null stays null.
  @TestVisible
  private static String toText(Object value) {
    return value == null ? null : String.valueOf(value);
  }

  // Null-safe cut to a field's maximum length.
  @TestVisible
  private static String left(String value, Integer maxLength) {
    return value == null ? null : value.left(maxLength);
  }
}
