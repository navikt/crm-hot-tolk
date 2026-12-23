public with sharing class HOT_ServiceAppointmentHistoryController {
    private static final String RELEASE_FIELD = 'HOT_IsReleasedToTjenesteleverandor__c';

    @AuraEnabled(cacheable=true)
    public static List<HOT_ServiceAppointmentHistoryRow> getServiceAppointmentHistory(Id serviceAppointmentId) {
        if (serviceAppointmentId == null || serviceAppointmentId.getSObjectType() != ServiceAppointment.SObjectType) {
            throw new AuraHandledException('Oppgi et gyldig oppdrag.');
        }

        List<ServiceAppointment> appointments = [
            SELECT HOT_IsReleasedToTjenesteleverandor__c
            FROM ServiceAppointment
            WHERE Id = :serviceAppointmentId
        ];
        List<HOT_ServiceAppointmentHistoryRow> history = new List<HOT_ServiceAppointmentHistoryRow>();
        if (appointments.isEmpty()) {
            return history;
        }

        List<ServiceAppointmentHistory> releaseChanges = [
            SELECT Id, CreatedDate, NewValue
            FROM ServiceAppointmentHistory
            WHERE ServiceAppointmentId = :serviceAppointmentId AND Field = :RELEASE_FIELD
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 2
        ];
        Boolean isReleased = appointments[0].HOT_IsReleasedToTjenesteleverandor__c;
        if (releaseChanges.isEmpty() || String.valueOf(releaseChanges[0].NewValue) != String.valueOf(isReleased)) {
            return history;
        }

        Set<Id> releaseChangeIds = new Set<Id>{ releaseChanges[0].Id };
        Datetime releasedAt;
        Datetime unreleasedAt = null;
        if (isReleased) {
            releasedAt = releaseChanges[0].CreatedDate;
        } else {
            if (releaseChanges.size() < 2 || String.valueOf(releaseChanges[1].NewValue) != 'true') {
                return history;
            }
            releasedAt = releaseChanges[1].CreatedDate;
            unreleasedAt = releaseChanges[0].CreatedDate;
            releaseChangeIds.add(releaseChanges[1].Id);
        }

        List<ServiceAppointmentHistory> entries;
        if (isReleased) {
            entries = [
                SELECT Id, CreatedDate, Field, OldValue, NewValue
                FROM ServiceAppointmentHistory
                WHERE
                    ServiceAppointmentId = :serviceAppointmentId
                    AND (CreatedDate > :releasedAt
                    OR Id IN :releaseChangeIds)
                ORDER BY CreatedDate DESC, Id DESC
            ];
        } else {
            entries = [
                SELECT Id, CreatedDate, Field, OldValue, NewValue
                FROM ServiceAppointmentHistory
                WHERE
                    ServiceAppointmentId = :serviceAppointmentId
                    AND ((CreatedDate > :releasedAt
                    AND CreatedDate < :unreleasedAt)
                    OR Id IN :releaseChangeIds)
                ORDER BY CreatedDate DESC, Id DESC
            ];
        }

        Map<String, Schema.SObjectField> fieldsByApiName = Schema.SObjectType.ServiceAppointment.fields.getMap();
        for (ServiceAppointmentHistory entry : entries) {
            Schema.SObjectField changedField = fieldsByApiName.get(entry.Field);
            if (changedField == null) {
                continue;
            }

            Schema.DescribeFieldResult fieldDetails = changedField.getDescribe();
            if (fieldDetails.isAccessible()) {
                history.add(new HOT_ServiceAppointmentHistoryRow(entry, fieldDetails.getLabel()));
            }
        }
        return history;
    }
}
