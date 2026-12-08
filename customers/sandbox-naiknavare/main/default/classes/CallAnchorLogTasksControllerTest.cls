@IsTest
private class CallAnchorLogTasksControllerTest {
  @IsTest
  static void listsOnlyTasksOfTheLog() {
    CallAnchor_Log__c target = new CallAnchor_Log__c();
    CallAnchor_Log__c other = new CallAnchor_Log__c();
    insert new List<CallAnchor_Log__c>{ target, other };
    insert new List<Task>{
      new Task(Subject = 'Call', CallAnchor_Log__c = target.Id),
      new Task(Subject = 'Follow-up', CallAnchor_Log__c = target.Id),
      new Task(Subject = 'Other', CallAnchor_Log__c = other.Id),
      new Task(Subject = 'Unlinked')
    };
    List<Task> tasks = CallAnchorLogTasksController.getTasks(target.Id);
    System.assertEquals(2, tasks.size());
    System.assertEquals('Call', tasks[0].Subject);
  }

  @IsTest
  static void rejectsWrongIds() {
    for (Id invalidId : new List<Id>{ null, UserInfo.getUserId() }) {
      Boolean rejected = false;
      try {
        CallAnchorLogTasksController.getTasks(invalidId);
      } catch (AuraHandledException e) {
        rejected = true;
      }
      System.assert(rejected, 'Must reject missing and non-log Ids');
    }
  }
}
