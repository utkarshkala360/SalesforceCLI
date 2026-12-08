public with sharing class CallAnchorLogTasksController {
  // Salesforce has no related list for a custom lookup on Task, so the log page lists its Tasks with this.
  @AuraEnabled(cacheable=true)
  public static List<Task> getTasks(Id logId) {
    if (
      logId == null ||
      logId.getSObjectType() != CallAnchor_Log__c.SObjectType
    ) {
      throw new AuraHandledException(
        'Open this list from a CallAnchor Log record.'
      );
    }
    return [
      SELECT
        Id,
        Subject,
        Status,
        ActivityDate,
        Owner.Name,
        What.Name,
        CreatedDate
      FROM Task
      WHERE CallAnchor_Log__c = :logId
      WITH USER_MODE
      ORDER BY CreatedDate ASC
      LIMIT 50
    ];
  }
}
