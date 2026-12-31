/**
 * Controller for the instantDocsBookingGeneration component on the Booking record page.
 * Finds the booking's Tower and Project and the document templates of that Tower.
 * Everything else (annexure lookup, generation, progress) is InstantDocsBulkGenerationController,
 * which the component calls directly.
 */
public with sharing class InstantDocsBookingGenerationController {
    private static final String BOOKING_OBJECT = 'Booking__c';

    // The booking with its Unit, Tower and Project, plus the Tower's document templates.
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getBookingContext(Id bookingId) {
        Booking__c booking = [
            SELECT
                Id,
                Name,
                Unit__c,
                Unit__r.Name,
                Unit__r.Tower__c,
                Unit__r.Tower__r.Name,
                Unit__r.Tower__r.Project__c,
                Unit__r.Tower__r.Project__r.Name
            FROM Booking__c
            WHERE Id = :bookingId
            WITH USER_MODE
        ];

        // Only templates built on Booking can generate a document for a booking.
        List<X360_InstantDocs_Document_Template__c> templates = new List<X360_InstantDocs_Document_Template__c>();
        Id towerId = booking.Unit__r?.Tower__c;
        if (towerId != null) {
            for (
                X360_InstantDocs_Document_Template__c template : InstantDocsBulkGenerationController.getDocumentTemplates(
                    towerId
                )
            ) {
                if (template.Template__r.x360dc__SObject_Name__c == BOOKING_OBJECT) {
                    templates.add(template);
                }
            }
        }

        return new Map<String, Object>{ 'booking' => booking, 'templates' => templates };
    }
}