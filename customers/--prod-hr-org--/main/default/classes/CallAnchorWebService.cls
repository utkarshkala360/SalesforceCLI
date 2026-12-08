@RestResource(urlMapping='/CallAnchorWebhooks/*')
global with sharing class CallAnchorWebService {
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
  }

  global class CallData {
    public String id;
    public String callType;
    public String agentName;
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

      // ---- Look up the caller FIRST, before creating anything ----
      MatchResult match = findMatch(payload.call.calleePhone);

      if (!match.isKnown) {
        // Unknown caller -> no Task should be created
        res.statusCode = 404; // change to 404 if you'd rather flag it as "not found"
        res.responseBody = Blob.valueOf(
          '{"status":"unknown_caller","message":"No matching Contact or Prospects__c found. No Task created."}'
        );
        return;
      }

      Task recordTask = buildTask(payload, match);

      if (recordTask != null) {
        res.statusCode = 200;
        res.responseBody = Blob.valueOf(
          '{"status":"ok","taskId":"' + recordTask.Id + '"}'
        );
      } else {
        res.statusCode = 500;
        res.responseBody = Blob.valueOf(
          '{"error":"Known caller matched but Task creation failed. Check debug logs."}'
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

  global static MatchResult findMatch(String rawPhone) {
    MatchResult result = new MatchResult();

    String cleanNumber = rawPhone.replaceAll('[^0-9]', '');
    if (cleanNumber.length() > 10) {
      cleanNumber = cleanNumber.right(10);
    }
    String likePattern = '%' + cleanNumber + '%';

    // ---- Step 1: Contact first -> means Prospect already converted ----
    List<Contact> matchedContacts = [
      SELECT Id, Name, AccountId
      FROM Contact
      WHERE Phone LIKE :likePattern OR MobilePhone LIKE :likePattern
      LIMIT 1
    ];

    if (!matchedContacts.isEmpty()) {
      Contact c = matchedContacts[0];
      result.isKnown = true;
      result.whoId = c.Id;
      result.whatId = c.AccountId; // may be null if no Account — that's fine, WhatId is optional
      return result;
    }

    // ---- Step 1b: No Contact matched -> check if the number sits directly on an Account
    //      (covers Accounts created without a Contact, e.g. converted-but-no-contact case) ----
    List<Account> matchedAccounts = [
      SELECT Id, Name
      FROM Account
      WHERE Phone LIKE :likePattern
      LIMIT 1
    ];

    if (!matchedAccounts.isEmpty()) {
      result.isKnown = true;
      result.whatId = matchedAccounts[0].Id;
      return result;
    }

    // ---- Step 2: Not converted yet -> check Prospects__c ----
    List<Prospects__c> matchedProspects = [
      SELECT Id, Name
      FROM Prospects__c
      WHERE Phone__c LIKE :likePattern OR MobilePhone__c LIKE :likePattern
      LIMIT 1
    ];

    if (!matchedProspects.isEmpty()) {
      result.isKnown = true;
      result.whatId = matchedProspects[0].Id;
      return result;
    }

    // Neither found -> stays isKnown = false
    return result;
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
      t.Subject = subject;
      t.ActivityDate = payloadData.call.startedAt != null
        ? payloadData.call.startedAt.date()
        : Date.today();
      t.Meeting_recording_link__c = payloadData.call.recordingUrl;
      t.tdc_cti__Call_Type__c = payloadData.call.callType;
      t.tdc_cti__Disposition__c = payloadData.call.dispositionLabel;
      t.CallDurationInSeconds = payloadData.call.durationSeconds;

      // ---- Null-safe disposition.fields parsing ----
      Map<String, Object> fields = new Map<String, Object>();
      if (payloadData.disposition != null) {
        Map<String, Object> dispositionObj = (Map<String, Object>) payloadData.disposition;
        Object fieldsRaw = dispositionObj.get('fields');
        if (fieldsRaw != null) {
          fields = (Map<String, Object>) fieldsRaw;
        }
      }

      t.Description = (String) fields.get('note');
      t.Outcome__c = (String) fields.get('outcome');
      //t.Note__c     = (String) fields.get('note');

      Object scheduledAtRaw = fields.get('scheduled-at');
      if (scheduledAtRaw != null) {
        String scheduledAtStr = (String) scheduledAtRaw;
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
}
