public with sharing class HOT_ServiceAppointmentHistoryController {
    private static final String RELEASE_FIELD = 'HOT_IsReleasedToTjenesteleverandor__c';
    private static final String RESOURCE_HISTORY_PERMISSION = 'HOT_ViewServiceProviderAssignmentHistory';

    @AuraEnabled(cacheable=true)
    public static List<HOT_ServiceAppointmentHistoryRow> getServiceAppointmentHistory(Id serviceAppointmentId) {
        validateAppointmentId(serviceAppointmentId);

        List<ServiceAppointment> appointments = [
            SELECT HOT_IsReleasedToTjenesteleverandor__c
            FROM ServiceAppointment
            WHERE Id = :serviceAppointmentId
        ];
        List<HOT_ServiceAppointmentHistoryRow> history = new List<HOT_ServiceAppointmentHistoryRow>();
        if (appointments.isEmpty()) {
            return history;
        }

        Boolean isReleased = appointments[0].HOT_IsReleasedToTjenesteleverandor__c;
        ReleasePeriod period = calculateReleasePeriod(isReleased, getReleaseChanges(serviceAppointmentId));
        if (period == null) {
            return history;
        }

        Datetime releasedAt = period.releasedAt;
        Datetime unreleasedAt = period.unreleasedAt;
        Set<Id> releaseChangeIds = period.changeIds;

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

    /**
     * @description Returns only the permitted assignment events within the last proven release period.
     * @param serviceAppointmentId Appointment to read, subject to the caller's access.
     * @return Assignment events in creation order, with resource names only where readable.
     */
    @AuraEnabled(cacheable=true)
    public static List<HOT_ServiceProviderAssignmentHistoryRow> getHistoricallyAssignedResources(
        Id serviceAppointmentId
    ) {
        validateAppointmentId(serviceAppointmentId);
        if (!FeatureManagement.checkPermission(RESOURCE_HISTORY_PERMISSION)) {
            throw new AuraHandledException('Du har ikke tilgang til historisk tildelte ressurser.');
        }

        try {
            List<ServiceAppointment> appointments = [
                SELECT HOT_IsReleasedToTjenesteleverandor__c
                FROM ServiceAppointment
                WHERE Id = :serviceAppointmentId
                WITH USER_MODE
            ];
            if (appointments.isEmpty()) {
                return new List<HOT_ServiceProviderAssignmentHistoryRow>();
            }

            ReleasePeriod period = calculateReleasePeriod(
                appointments[0].HOT_IsReleasedToTjenesteleverandor__c,
                getReleaseChanges(serviceAppointmentId)
            );
            return getAssignmentEvents(serviceAppointmentId, period);
        } catch (QueryException e) {
            throw new AuraHandledException('Kunne ikke hente historisk tildelte ressurser.');
        }
    }

    @TestVisible
    private static List<HOT_ServiceProviderAssignmentHistoryRow> getAssignmentEvents(
        Id appointmentId,
        ReleasePeriod period
    ) {
        List<HOT_ServiceProviderAssignmentHistoryRow> rows = new List<HOT_ServiceProviderAssignmentHistoryRow>();
        if (period == null || !period.unambiguous) {
            return rows;
        }

        Datetime releasedAt = period.releasedAt;
        Datetime unreleasedAt = period.unreleasedAt;
        // The custom permission grants this projection only. HAR object Read would expose all periods
        // through its parent sharing, including via APIs. The caller has already checked the appointment in user mode.
        // Strict inequalities omit events whose position relative to a boundary cannot be established.
        List<HOT_HistoricallyAssignedResource__c> events;
        if (unreleasedAt == null) {
            events = [
                SELECT Id, Name, ServiceResource__c, Status__c, StatusComment__c, CreatedDate
                FROM HOT_HistoricallyAssignedResource__c
                WHERE ServiceAppointment__c = :appointmentId AND CreatedDate > :releasedAt
                WITH SYSTEM_MODE
                ORDER BY CreatedDate ASC, Id ASC
            ];
        } else {
            events = [
                SELECT Id, Name, ServiceResource__c, Status__c, StatusComment__c, CreatedDate
                FROM HOT_HistoricallyAssignedResource__c
                WHERE
                    ServiceAppointment__c = :appointmentId
                    AND CreatedDate > :releasedAt
                    AND CreatedDate < :unreleasedAt
                WITH SYSTEM_MODE
                ORDER BY CreatedDate ASC, Id ASC
            ];
        }

        Map<Id, ServiceResource> resources = getReadableResources(events);
        for (HOT_HistoricallyAssignedResource__c entry : events) {
            rows.add(new HOT_ServiceProviderAssignmentHistoryRow(entry, resources.get(entry.ServiceResource__c)?.Name));
        }
        return rows;
    }

    private static Map<Id, ServiceResource> getReadableResources(List<HOT_HistoricallyAssignedResource__c> events) {
        Set<Id> resourceIds = new Set<Id>();
        for (HOT_HistoricallyAssignedResource__c entry : events) {
            if (entry.ServiceResource__c != null) {
                resourceIds.add(entry.ServiceResource__c);
            }
        }
        if (
            resourceIds.isEmpty() ||
            !ServiceResource.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible() ||
            !ServiceResource.Name.getDescribe().isAccessible()
        ) {
            return new Map<Id, ServiceResource>();
        }
        return new Map<Id, ServiceResource>(
            [
                SELECT Id, Name
                FROM ServiceResource
                WHERE Id IN :resourceIds
                WITH USER_MODE
            ]
        );
    }

    private static void validateAppointmentId(Id appointmentId) {
        if (appointmentId == null || appointmentId.getSObjectType() != ServiceAppointment.SObjectType) {
            throw new AuraHandledException('Oppgi et gyldig oppdrag.');
        }
    }

    private static List<ReleaseChange> getReleaseChanges(Id appointmentId) {
        List<ReleaseChange> changes = new List<ReleaseChange>();
        // These audit values identify the boundaries; the new endpoint never returns them.
        for (ServiceAppointmentHistory entry : [
            SELECT Id, CreatedDate, NewValue
            FROM ServiceAppointmentHistory
            WHERE ServiceAppointmentId = :appointmentId AND Field = :RELEASE_FIELD
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 3
        ]) {
            changes.add(new ReleaseChange(entry.Id, entry.CreatedDate, String.valueOf(entry.NewValue)));
        }
        return changes;
    }

    @TestVisible
    private static ReleasePeriod calculateReleasePeriod(Boolean isReleased, List<ReleaseChange> changes) {
        Integer startIndex = isReleased ? 0 : 1;
        if (
            changes.size() <= startIndex ||
            changes[0].newValue != String.valueOf(isReleased) ||
            changes[startIndex].newValue != 'true'
        ) {
            return null;
        }

        ReleaseChange startChange = changes[startIndex];
        ReleaseChange endChange = isReleased ? null : changes[0];
        ReleasePeriod period = new ReleasePeriod();
        period.releasedAt = startChange.createdDate;
        period.unreleasedAt = endChange?.createdDate;
        period.changeIds = new Set<Id>{ startChange.id };
        if (endChange != null) {
            period.changeIds.add(endChange.id);
        }
        // Keep the legacy history's boundary IDs, but never infer a period for assignments from tied or inconsistent changes.
        ReleaseChange previous = changes.size() > startIndex + 1 ? changes[startIndex + 1] : null;
        period.unambiguous =
            (endChange == null || period.releasedAt < period.unreleasedAt) &&
            (previous == null || (previous.newValue == 'false' && previous.createdDate < period.releasedAt));
        return period;
    }

    @TestVisible
    private class ReleasePeriod {
        private Datetime releasedAt;
        private Datetime unreleasedAt;
        private Set<Id> changeIds;
        private Boolean unambiguous;
    }

    @TestVisible
    private class ReleaseChange {
        private Id id;
        private Datetime createdDate;
        private String newValue;

        public ReleaseChange(Id id, Datetime createdDate, String newValue) {
            this.id = id;
            this.createdDate = createdDate;
            this.newValue = newValue;
        }
    }
}
