/**
 * @description Read-only projection of an assignment history event for the service provider portal.
 */
public with sharing class HOT_ServiceProviderAssignmentHistoryRow {
    @AuraEnabled
    public Id id { get; set; }
    @AuraEnabled
    public String name { get; set; }
    @AuraEnabled
    public String resourceName { get; set; }
    @AuraEnabled
    public String status { get; set; }
    @AuraEnabled
    public String statusComment { get; set; }
    @AuraEnabled
    public Datetime createdDate { get; set; }

    public HOT_ServiceProviderAssignmentHistoryRow(
        HOT_HistoricallyAssignedResource__c entry,
        String readableResourceName
    ) {
        id = entry.Id;
        name = entry.Name;
        resourceName = readableResourceName;
        status = entry.Status__c;
        statusComment = entry.StatusComment__c;
        createdDate = entry.CreatedDate;
    }
}
