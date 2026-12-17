public without sharing class HOT_EventController {
    private static void handleException(Exception e) {
        LoggerUtility logger = new LoggerUtility();
        logger.exception(e, CRM_ApplicationDomain.Domain.HOT);
        logger.publishSynch();
    }

    public static void deleteCanceledServiceAppointmentEvents(Set<Id> appointmentIds) {
        List<Event> eventsToDelete = [
            SELECT Id
            FROM Event
            WHERE
                WhatId IN :appointmentIds
                AND RecordType.DeveloperName = 'HOT_Events'
                AND HOT_IsCreatedFromSA__c = TRUE
            WITH SYSTEM_MODE
        ];
        if (!eventsToDelete.isEmpty()) {
            //delete as system eventsToDelete;
            Database.DeleteResult[] drList = Database.delete(eventsToDelete, false, System.AccessLevel.SYSTEM_MODE);
            handleDeleteResult(drList);
        }
    }

    public static void updateServiceAppointmentEvents(
        List<ServiceAppointment> serviceAppointments,
        Map<Id, sObject> triggerOldMap
    ) {
        Map<Id, ServiceAppointment> saToUpdateMap = new Map<Id, ServiceAppointment>();

        Set<Id> saIds = new Set<Id>();
        for (ServiceAppointment sa : serviceAppointments) {
            saIds.add(sa.Id);
        }

        //hent eksisterende events først
        Map<Id, Event> existingEvents = new Map<Id, Event>();
        for (Event ev : [
            SELECT Id, WhatId, OwnerId
            FROM Event
            WHERE WhatId IN :saIds
        ]) {
            existingEvents.put(ev.WhatId, ev);
        }

        for (ServiceAppointment serviceAppointment : serviceAppointments) {
            ServiceAppointment oldServiceAppointment = (ServiceAppointment) triggerOldMap.get(serviceAppointment.Id);
            Boolean eventExists = existingEvents.containsKey(serviceAppointment.Id);

            // Når tolk er endret, oppdater eventet

            Boolean canUpdateEvent =
                serviceAppointment.HOT_AssignedResourceId__c != null &&
                serviceAppointment.Status == 'Dispatched' &&
                serviceAppointment.HOT_IsEmployedInterpreter__c &&
                eventExists;

            Boolean assignedResourceChanged =
                oldServiceAppointment.HOT_AssignedResourceId__c != null &&
                serviceAppointment.HOT_AssignedResourceId__c != oldServiceAppointment.HOT_AssignedResourceId__c;

            Boolean upcomingAddressChanged =
                serviceAppointment.HOT_AddressFormated__c != oldServiceAppointment.HOT_AddressFormated__c &&
                serviceAppointment.SchedStartTime >= Date.today();

            if (canUpdateEvent && (assignedResourceChanged || upcomingAddressChanged)) {
                saToUpdateMap.put(serviceAppointment.Id, serviceAppointment);
            }
        }

        if (!saToUpdateMap.isEmpty()) {
            updateExistingEvents(existingEvents, saToUpdateMap);
        }
    }

    public static void updateExistingEvents(Map<Id, Event> existingEvents, Map<Id, ServiceAppointment> updatedSA) {
        List<Event> eventsToUpdate = new List<Event>();

        for (Id saId : updatedSA.keySet()) {
            Event ev = existingEvents.get(saId);
            if (ev == null)
                continue;

            ServiceAppointment sa = updatedSA.get(saId);
            ev.OwnerId = sa.HOT_AssignedResourceId__c;

            eventsToUpdate.add(ev);
        }

        if (!eventsToUpdate.isEmpty()) {
            try {
                update eventsToUpdate;
            } catch (Exception e) {
                handleException(e);
            }
        }
    }
    private static void handleDeleteResult(List<Database.DeleteResult> drList) {
        //List<Database.Error> errors = new List<Database.Error>();
        Map<Id, List<Database.Error>> errors = new Map<Id, List<Database.Error>>();

        for (Database.DeleteResult dr : drList) {
            if (dr.isSuccess()) {
                continue;
            }
            errors.put(dr.getId(), dr.getErrors());
        }

        if (errors.size() > 0) {
            LoggerUtility logger = new LoggerUtility();
            logger.logMessage(
                LoggerUtility.LogLevel.Error,
                null,
                'HOT_EventController',
                'Database.DeleteResult related delete of events.',
                JSON.serializePretty(errors),
                null,
                CRM_ApplicationDomain.Domain.HOT
            );
            logger.publish();
        }
    }
}
