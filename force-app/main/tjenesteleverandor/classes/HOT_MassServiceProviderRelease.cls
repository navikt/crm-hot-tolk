public with sharing class HOT_MassServiceProviderRelease {
    public class Request {
        @InvocableVariable(required=true)
        public List<Id> appointmentIds;
        @InvocableVariable
        public Boolean confirmRelease;
        @InvocableVariable
        public String editedNotes;
    }

    public class Result {
        @InvocableVariable
        public String reviewRows;
        @InvocableVariable
        public List<Id> eligibleIds = new List<Id>();
        @InvocableVariable
        public String message;
    }

    private class ReviewRow {
        public ServiceAppointment appointment;
        public String reason;

        private ReviewRow(ServiceAppointment appointment, String reason) {
            this.appointment = appointment;
            this.reason = reason;
        }
    }

    public class ReleaseException extends Exception {
    }

    @InvocableMethod(label='Kontroller og frigi oppdrag til tjenesteleverandør')
    public static List<Result> processSelection(List<Request> requests) {
        String profileName = [SELECT Name FROM Profile WHERE Id = :UserInfo.getProfileId()].Name;
        if (profileName != 'System Administrator' && profileName != 'Systemadministrator') {
            throw new ReleaseException('Du har ikke tillatelse til å gjøre dette');
        }

        Set<Id> previewIds = new Set<Id>();
        Set<Id> releaseIds = new Set<Id>();
        for (Request request : requests) {
            if (request.appointmentIds == null || request.appointmentIds.isEmpty()) {
                throw new ReleaseException('Marker minst ett oppdrag.');
            }
            if (request.confirmRelease == true) {
                releaseIds.addAll(request.appointmentIds);
            } else {
                previewIds.addAll(request.appointmentIds);
            }
        }

        Map<Id, ServiceAppointment> previewAppointments = getAppointments(previewIds, false);
        Map<Id, ServiceAppointment> releaseAppointments = getAppointments(releaseIds, true);
        Map<Id, ServiceAppointment> updates = new Map<Id, ServiceAppointment>();
        List<Result> results = new List<Result>();

        for (Request request : requests) {
            Result result = new Result();
            Boolean confirm = request.confirmRelease == true;
            Map<Id, ServiceAppointment> appointments = confirm ? releaseAppointments : previewAppointments;
            Map<String, String> notes = new Map<String, String>();
            if (confirm && String.isNotBlank(request.editedNotes)) {
                notes = (Map<String, String>) JSON.deserialize(request.editedNotes, Map<String, String>.class);
            }
            List<ReviewRow> rows = new List<ReviewRow>();
            List<String> skipped = new List<String>();
            Integer missing = 0;
            Integer released = 0;

            for (Id appointmentId : new Set<Id>(request.appointmentIds)) {
                ServiceAppointment appointment = appointments.get(appointmentId);
                if (appointment == null) {
                    missing++;
                    continue;
                }

                String reason = ineligibleReason(appointment);
                if (!confirm) {
                    rows.add(new ReviewRow(appointment, reason));
                    if (reason == null) {
                        result.eligibleIds.add(appointmentId);
                    }
                } else if (reason != null) {
                    skipped.add(appointment.AppointmentNumber + ': ' + reason);
                } else {
                    if (updates.containsKey(appointmentId)) {
                        throw new ReleaseException('Et oppdrag kan ikke frigis fra flere valg samtidig.');
                    }
                    ServiceAppointment change = new ServiceAppointment(
                        Id = appointmentId,
                        HOT_IsReleasedToTjenesteleverandor__c = true,
                        HOT_TjenesteleverandorStatus__c = 'Transferred',
                        HOT_FreelanceSubject__c = appointment.HOT_FreelanceSubject__c ?? appointment.Subject
                    );
                    String noteKey = String.valueOf(appointment.Id);
                    if (notes.containsKey(noteKey)) {
                        change.HOT_MessageToServiceProvider__c = notes.get(noteKey);
                    }
                    updates.put(appointmentId, change);
                    released++;
                }
            }

            List<String> messages = new List<String>();
            if (confirm) {
                messages.add('Antall oppdrag frigitt til tjenesteleverandør: ' + released);
                if (!skipped.isEmpty()) {
                    messages.add('Hoppet over: ' + String.join(skipped, ' '));
                }
            } else {
                result.reviewRows = JSON.serialize(rows);
            }
            if (missing > 0) {
                messages.add('Antall valgte oppdrag som ikke ble funnet eller ikke er tilgjengelige: ' + missing + '.');
            }
            result.message = String.join(messages, ' ');
            results.add(result);
        }

        if (!updates.isEmpty()) {
            update as user updates.values();
        }
        return results;
    }

    private static Map<Id, ServiceAppointment> getAppointments(Set<Id> ids, Boolean lockRows) {
        if (ids.isEmpty()) {
            return new Map<Id, ServiceAppointment>();
        }
        List<ServiceAppointment> appointments = Database.query(
            'SELECT Id, AppointmentNumber, Subject, EarliestStartTime, DueDate, HOT_WorkTypeName__c, ' +
                'HOT_IsScreenInterpreterNew__c, Status, HOT_IsReleasedToTjenesteleverandor__c, HOT_FreelanceSubject__c, ' +
                'HOT_MessageToServiceProvider__c ' +
                'FROM ServiceAppointment WHERE Id IN :ids' +
                (lockRows ? ' FOR UPDATE' : '')
        );
        return new Map<Id, ServiceAppointment>(appointments);
    }

    private static String ineligibleReason(ServiceAppointment appointment) {
        if (appointment.HOT_IsReleasedToTjenesteleverandor__c != false) {
            return 'Oppdraget er allerede overført til leverandør.';
        }
        return appointment.Status == 'None' ? null : 'Oppdraget kan ikke frigis med gjeldende status.';
    }
}
