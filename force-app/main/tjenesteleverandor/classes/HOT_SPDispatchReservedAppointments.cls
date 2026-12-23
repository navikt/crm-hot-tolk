/** Dispatches provider reservations without replacing the existing interpreter assignment. */
public with sharing class HOT_SPDispatchReservedAppointments {
    /** One Flow interview's selection. */
    public class Request {
        @InvocableVariable(required=true label='Service Appointment IDs')
        public List<String> recordIds;
    }

    /** Per-interview summary and parallel collections of per-row outcomes. */
    public class Result {
        @InvocableVariable(label='Dispatched Count')
        public Integer dispatchedCount = 0;

        @InvocableVariable(label='Failed Appointments Text' description='Failure details in selection order.')
        public String failedAppointmentsText;

        // Internal row outcomes, kept in input order (including duplicates).
        public List<String> resultRecordIds = new List<String>();
        public List<String> resultCodes = new List<String>();
        public List<String> resultMessages = new List<String>();
    }

    private class Selection {
        private Result result;
        private Integer rowIndex;

        /**
         * Adds a row to the response before the selection is validated.
         * @param result The response that owns this row.
         * @param recordId The input ID as supplied by Flow.
         */
        public Selection(Result result, String recordId) {
            this.result = result;
            this.rowIndex = result.resultRecordIds.size();
            result.resultRecordIds.add(recordId);
            result.resultCodes.add('UNAVAILABLE');
            result.resultMessages.add('Kunne ikke kontrollere oppdraget. Last inn listen på nytt.');
        }

        /**
         * Records the row's final outcome.
         * @param code A machine-readable outcome.
         * @param message A display message for Flow.
         */
        public void finish(String code, String message) {
            result.resultCodes[rowIndex] = code;
            result.resultMessages[rowIndex] = message;
            if (code == 'DISPATCHED') {
                result.dispatchedCount++;
            }
        }
    }

    /**
     * Dispatches each distinct eligible appointment. The first occurrence owns the outcome for duplicate selections.
     * @param requests Flow interviews in invocation order.
     * @return One result per request, in the same order.
     */
    @InvocableMethod(label='Dispatch Reserved Appointments')
    public static List<Result> dispatch(List<Request> requests) {
        List<Result> results = new List<Result>();
        if (requests == null) {
            return results;
        }

        Map<Id, Selection> selections = new Map<Id, Selection>();
        Map<String, Id> appointmentIdsByInput = new Map<String, Id>();
        for (Request request : requests) {
            results.add(collectSelections(request, selections, appointmentIdsByInput));
        }

        if (!selections.isEmpty()) {
            List<ServiceAppointment> updates = getEligibleUpdates(selections);
            if (!updates.isEmpty()) {
                saveUpdates(updates, selections);
            }
        }
        Map<Id, ServiceAppointment> failedAppointments = getFailedAppointments(results, appointmentIdsByInput);
        for (Result result : results) {
            summarizeFailures(result, appointmentIdsByInput, failedAppointments);
        }
        return results;
    }

    private static Result collectSelections(
        Request request,
        Map<Id, Selection> selections,
        Map<String, Id> appointmentIdsByInput
    ) {
        Result result = new Result();
        List<String> recordIds = request?.recordIds ?? new List<String>();
        if (recordIds.isEmpty()) {
            result.failedAppointmentsText = 'Velg oppdrag som skal tildeles.';
            return result;
        }
        for (String rawId : recordIds) {
            Selection row = new Selection(result, rawId);
            Id appointmentId = parseAppointmentId(rawId);
            if (appointmentId == null) {
                row.finish('INVALID_ID', 'Ugyldig oppdrag.');
                continue;
            }
            appointmentIdsByInput.put(rawId, appointmentId);
            if (selections.containsKey(appointmentId)) {
                row.finish('DUPLICATE', 'Oppdraget er allerede valgt.');
            } else {
                selections.put(appointmentId, row);
            }
        }
        return result;
    }

    private static Map<Id, ServiceAppointment> getFailedAppointments(
        List<Result> results,
        Map<String, Id> appointmentIdsByInput
    ) {
        Set<Id> failedIds = new Set<Id>();
        for (Result result : results) {
            for (Integer i = 0; i < result.resultCodes.size(); i++) {
                if (result.resultCodes[i] != 'DISPATCHED' && result.resultCodes[i] != 'INVALID_ID') {
                    failedIds.add(appointmentIdsByInput.get(result.resultRecordIds[i]));
                }
            }
        }
        if (failedIds.isEmpty()) {
            return new Map<Id, ServiceAppointment>();
        }

        try {
            return new Map<Id, ServiceAppointment>(
                [
                    SELECT Id, AppointmentNumber
                    FROM ServiceAppointment
                    WHERE Id IN :failedIds
                    WITH USER_MODE
                ]
            );
        } catch (QueryException error) {
            // Display only: keep the submitted labels if the lookup isn't permitted or fails.
            return new Map<Id, ServiceAppointment>();
        }
    }

    private static void summarizeFailures(
        Result result,
        Map<String, Id> appointmentIdsByInput,
        Map<Id, ServiceAppointment> failedAppointments
    ) {
        List<String> failures = new List<String>();
        for (Integer i = 0; i < result.resultCodes.size(); i++) {
            if (result.resultCodes[i] != 'DISPATCHED') {
                String rawId = result.resultRecordIds[i];
                ServiceAppointment appointment = failedAppointments.get(appointmentIdsByInput.get(rawId));
                String appointmentNumber = appointment?.AppointmentNumber;
                String label = String.isBlank(appointmentNumber) ? rawId : appointmentNumber;
                String displayLabel = String.isBlank(label)
                    ? '(mangler ID)'
                    : label.replace('\r', ' ').replace('\n', ' ').escapeHtml4();
                failures.add(displayLabel + ' - ' + result.resultMessages[i]);
            }
        }
        if (!failures.isEmpty()) {
            result.failedAppointmentsText = String.join(failures, '\n');
        }
    }

    private static Id parseAppointmentId(String rawId) {
        if (String.isBlank(rawId)) {
            return null;
        }
        try {
            Id recordId = Id.valueOf(rawId.trim());
            return recordId.getSObjectType() == ServiceAppointment.SObjectType ? recordId : null;
        } catch (Exception error) {
            return null;
        }
    }

    private static List<ServiceAppointment> getEligibleUpdates(Map<Id, Selection> selections) {
        List<ServiceAppointment> updates = new List<ServiceAppointment>();
        Map<Id, Datetime> endTimeByAppointment;
        Set<Id> reservedAppointmentIds;
        try {
            endTimeByAppointment = getLockedCandidates(selections.keySet());
            reservedAppointmentIds = getAppointmentsWithEligibleReservations(endTimeByAppointment.keySet());
        } catch (QueryException error) {
            // Leave unchecked selections UNAVAILABLE rather than retrying with elevated permissions.
            return updates;
        }

        Datetime now = Datetime.now();
        for (Id appointmentId : selections.keySet()) {
            if (reservedAppointmentIds.contains(appointmentId) && endTimeByAppointment.get(appointmentId) > now) {
                updates.add(
                    new ServiceAppointment(
                        Id = appointmentId,
                        Status = 'Dispatched',
                        HOT_IsReleasedToFreelance__c = true
                    )
                );
            } else {
                selections.get(appointmentId)
                    .finish('NOT_ELIGIBLE', 'Oppdraget er ikke tilgjengelig som reservasjon for en aktiv frilanstolk.');
            }
        }
        return updates;
    }

    private static Map<Id, Datetime> getLockedCandidates(Set<Id> appointmentIds) {
        Map<Id, Datetime> endTimeByAppointment = new Map<Id, Datetime>();
        Datetime now = Datetime.now();
        List<ServiceAppointment> appointments = [
            SELECT
                Id,
                Status,
                SchedEndTime,
                HOT_TjenesteleverandorStatus__c,
                HOT_IsReleasedToTjenesteleverandor__c,
                HOT_IsReleasedToFreelance__c,
                HOT_NumberOfAssignedResources__c
            FROM ServiceAppointment
            WHERE Id IN :appointmentIds AND SchedEndTime > :now
            WITH USER_MODE
            FOR UPDATE
        ];
        for (ServiceAppointment appointment : appointments) {
            // This unfiltered parent roll-up counts all assignments, even if a child is hidden from the caller.
            if (
                appointment.Status == 'Scheduled' &&
                appointment.HOT_TjenesteleverandorStatus__c == 'Accepted' &&
                appointment.HOT_IsReleasedToTjenesteleverandor__c &&
                appointment.HOT_IsReleasedToFreelance__c &&
                appointment.HOT_NumberOfAssignedResources__c == 1 &&
                appointment.SchedEndTime != null
            ) {
                endTimeByAppointment.put(appointment.Id, appointment.SchedEndTime);
            }
        }

        return endTimeByAppointment;
    }

    private static Set<Id> getAppointmentsWithEligibleReservations(Set<Id> appointmentIds) {
        Set<Id> eligibleAppointmentIds = new Set<Id>();
        if (appointmentIds.isEmpty()) {
            return eligibleAppointmentIds;
        }

        Map<Id, Id> interpreterByAppointment = new Map<Id, Id>();
        List<AssignedResource> reservations = [
            SELECT ServiceAppointmentId, ServiceResourceId
            FROM AssignedResource
            WHERE ServiceAppointmentId IN :appointmentIds
            WITH USER_MODE
            FOR UPDATE
        ];
        for (AssignedResource reservation : reservations) {
            Id appointmentId = reservation.ServiceAppointmentId;
            // Null marks an ambiguous reservation; never select one of several visible interpreters.
            interpreterByAppointment.put(
                appointmentId,
                interpreterByAppointment.containsKey(appointmentId) ? null : reservation.ServiceResourceId
            );
        }
        Set<Id> interpreterIds = new Set<Id>(interpreterByAppointment.values());
        interpreterIds.remove(null);
        if (interpreterIds.isEmpty()) {
            return eligibleAppointmentIds;
        }
        Set<Id> eligibleInterpreters = new Map<Id, ServiceResource>(
                [
                    SELECT Id
                    FROM ServiceResource
                    WHERE Id IN :interpreterIds AND IsActive = TRUE AND HOT_IsFreelanceInterpreter__c = TRUE
                    WITH USER_MODE
                ]
            )
            .keySet();
        for (Id appointmentId : interpreterByAppointment.keySet()) {
            if (eligibleInterpreters.contains(interpreterByAppointment.get(appointmentId))) {
                eligibleAppointmentIds.add(appointmentId);
            }
        }
        return eligibleAppointmentIds;
    }

    private static void saveUpdates(List<ServiceAppointment> updates, Map<Id, Selection> selections) {
        String failureMessage = 'Kunne ikke tildele oppdraget. Sjekk tilgangen og last inn listen på nytt.';
        try {
            // User mode also enforces edit access to each record and both fields.
            List<Database.SaveResult> saves = Database.update(updates, false, AccessLevel.USER_MODE);
            for (Integer i = 0; i < saves.size(); i++) {
                Selection row = selections.get(updates[i].Id);
                if (saves[i].isSuccess()) {
                    row.finish('DISPATCHED', 'Oppdraget er tildelt den reserverte tolken.');
                } else {
                    row.finish('UPDATE_FAILED', failureMessage);
                }
            }
        } catch (DmlException error) {
            for (ServiceAppointment appointment : updates) {
                selections.get(appointment.Id).finish('UPDATE_FAILED', failureMessage);
            }
        }
    }
}
