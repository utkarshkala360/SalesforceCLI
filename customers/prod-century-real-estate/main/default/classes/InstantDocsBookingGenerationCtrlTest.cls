/**
 * Tests for InstantDocsBookingGenerationController.
 */
@IsTest
private class InstantDocsBookingGenerationCtrlTest {
  @IsTest
  static void returnsTheTowerProjectAndBookingTemplates() {
    System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
      Tower__c tower = InstantDocsTestDataFactory.createTower();
      Booking__c booking = InstantDocsTestDataFactory.createBooking(tower);
      x360dc__Template__c bookingTemplate = InstantDocsTestDataFactory.createTemplate(
        'Agreement',
        'Booking__c',
        true
      );
      x360dc__Template__c otherTemplate = InstantDocsTestDataFactory.createTemplate(
        'Account Letter',
        'Account',
        true
      );
      InstantDocsTestDataFactory.linkTemplate(
        tower,
        bookingTemplate,
        'AFS',
        false
      );
      InstantDocsTestDataFactory.linkTemplate(
        tower,
        otherTemplate,
        'AFS',
        false
      );

      Test.startTest();
      Map<String, Object> context = InstantDocsBookingGenerationController.getBookingContext(
        booking.Id
      );
      Test.stopTest();

      Booking__c found = (Booking__c) context.get('booking');
      List<X360_InstantDocs_Document_Template__c> templates = (List<X360_InstantDocs_Document_Template__c>) context.get(
        'templates'
      );
      Assert.areEqual(
        tower.Id,
        found.Unit__r.Tower__c,
        'The tower comes from the booking unit'
      );
      Assert.areEqual(
        tower.Project__c,
        found.Unit__r.Tower__r.Project__c,
        'The project comes from the tower'
      );
      Assert.areEqual(
        'Test Project',
        found.Unit__r.Tower__r.Project__r.Name,
        'The project name is returned'
      );
      Assert.areEqual(
        1,
        templates.size(),
        'The template built on another object is left out'
      );
      Assert.areEqual(
        bookingTemplate.Id,
        templates[0].Template__c,
        'The Booking template is returned'
      );
    }
  }

  @IsTest
  static void returnsNoTemplatesForABookingWithoutAUnit() {
    System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
      Booking__c booking = InstantDocsTestDataFactory.createBooking(null);

      Test.startTest();
      Map<String, Object> context = InstantDocsBookingGenerationController.getBookingContext(
        booking.Id
      );
      Test.stopTest();

      Booking__c found = (Booking__c) context.get('booking');
      List<X360_InstantDocs_Document_Template__c> templates = (List<X360_InstantDocs_Document_Template__c>) context.get(
        'templates'
      );
      Assert.areEqual(booking.Id, found.Id, 'The booking is returned');
      Assert.isNull(found.Unit__c, 'The booking has no unit');
      Assert.isTrue(
        templates.isEmpty(),
        'Without a tower there are no templates'
      );
    }
  }
}
