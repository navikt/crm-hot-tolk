public with sharing class HOT_SPServiceResourceController {
    @AuraEnabled(cacheable=true)
    public static ServiceResource getServiceResourceDetails(Id recordId) {
        return [
            SELECT
                Id,
                HOT_Address__c,
                HOT_Email__c,
                HOT_MobilePhone__c,
                HOT_MobileDevice__c,
                HOT_NotificationChannel__c,
                Name,
                IsActive,
                HOT_PreferredRegions__c,
                HOT_Skilled__c,
                HOT_ServiceTerritory__r.Name,
                HOT_MoreInformation__c,
                Description
            FROM ServiceResource
            WHERE Id = :recordId
            LIMIT 1
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<ServiceResourceSkill> getServiceResourceSkills(Id resourceId) {
        return [
            SELECT SkillId, EffectiveEndDate, ServiceResourceId, Id, Skill.MasterLabel
            FROM ServiceResourceSkill
            WHERE ServiceResourceId = :resourceId
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<ServiceAppointment> getServiceResourceAppointments(Id resourceId) {
        return [
            SELECT Id, AppointmentNumber, EarliestStartTime, Status, Subject, DueDate
            FROM ServiceAppointment
            WHERE
                HOT_ServiceResource__c = :resourceId
                AND HOT_ServiceResource__c != NULL
                AND HOT_IsReleasedToTjenesteleverandor__c = TRUE
                AND Status IN ('Scheduled', 'Dispatched', 'Completed')
            ORDER BY EarliestStartTime DESC NULLS LAST, Id ASC
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<HOT_WageClaim__c> getServiceResourceWageClaims(Id resourceId) {
        return [
            SELECT
                Id,
                Name,
                ServiceAppointment__c,
                ServiceAppointmentName__c,
                StartTime__c,
                EndTime__c,
                toLabel(Reason__c),
                AssignmentType__c,
                WorkTypeName__c
            FROM HOT_WageClaim__c
            WHERE
                ServiceResource__c = :resourceId
                AND Type__c = 'Claim on Wage'
                AND Status__c != 'Rejected'
                AND ServiceAppointment__r.HOT_IsReleasedToTjenesteleverandor__c = TRUE
            ORDER BY StartTime__c DESC NULLS LAST, Id ASC
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<HOT_InterestedResource__c> getServiceResourceInterests(Id resourceId) {
        return [
            SELECT Id, Name, ServiceAppointment__c, AppointmentNumber__c, toLabel(Status__c), Comments__c
            FROM HOT_InterestedResource__c
            WHERE
                ServiceResource__c = :resourceId
                AND ServiceResource__c != NULL
                AND ServiceAppointment__r.HOT_IsReleasedToTjenesteleverandor__c = TRUE
            ORDER BY CreatedDate DESC, Id DESC
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<HOT_HistoricallyAssignedResource__c> getServiceResourceHistoricalAssignments(Id resourceId) {
        return [
            SELECT
                Id,
                Name,
                ServiceAppointment__c,
                ServiceAppointment__r.AppointmentNumber,
                SchedStartTime__c,
                SchedEndTime__c,
                Status__c,
                CanceledDate__c,
                StatusComment__c
            FROM HOT_HistoricallyAssignedResource__c
            WHERE
                ServiceResource__c = :resourceId
                AND ServiceResource__c != NULL
                AND ServiceAppointment__r.HOT_IsReleasedToTjenesteleverandor__c = TRUE
            ORDER BY SchedStartTime__c DESC NULLS LAST, Id DESC
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<ResourceAbsence> getServiceResourceAbsences(Id resourceId) {
        return [
            SELECT Id, AbsenceNumber, Start, End, toLabel(Type)
            FROM ResourceAbsence
            WHERE ResourceId IN (SELECT Id FROM ServiceResource WHERE Id = :resourceId)
            ORDER BY Start DESC, Id DESC
        ];
    }
}
