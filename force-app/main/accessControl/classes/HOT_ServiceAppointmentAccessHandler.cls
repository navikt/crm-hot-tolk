public without sharing class HOT_ServiceAppointmentAccessHandler extends MyTriggers {
    private static final Set<String> TJENESTELEVERANDOR_SHARED_STATUSES = new Set<String>{ 'Transferred', 'Accepted' };

    public override void onAfterUpdate(Map<Id, sObject> triggerOldMap) {
        List<Id> serviceAppointmentsWithUpdatedStatusDispatched = new List<Id>();
        Set<Id> serviceAppointmentsHiddenNow = new Set<Id>();
        Set<Id> sharedWithTjenesteleverandorServiceAppointmentIds = new Set<Id>();
        Set<Id> removedFromTjenesteleverandorServiceAppointmentIds = new Set<Id>();
        Set<Id> tjenesteleverandorAppointmentsWithNewOwner = new Set<Id>();

        for (ServiceAppointment sa : (List<ServiceAppointment>) records) {
            ServiceAppointment oldRecord = (ServiceAppointment) triggerOldMap.get(sa.Id);
            Boolean isSharedWithTjenesteleverandor = TJENESTELEVERANDOR_SHARED_STATUSES.contains(
                sa.HOT_TjenesteleverandorStatus__c
            );
            if (sa.Status != oldRecord.Status && sa.Status == 'Dispatched' && !system.isBatch()) {
                serviceAppointmentsWithUpdatedStatusDispatched.add(sa.Id);
            }
            if (sa.OwnerId != oldRecord.OwnerId && isSharedWithTjenesteleverandor && !sa.HOT_DelPol_IsHideRecord__c) {
                tjenesteleverandorAppointmentsWithNewOwner.add(sa.Id);
            }
            if (sa.HOT_TjenesteleverandorStatus__c != oldRecord.HOT_TjenesteleverandorStatus__c) {
                if (isSharedWithTjenesteleverandor) {
                    sharedWithTjenesteleverandorServiceAppointmentIds.add(sa.Id);
                } else if (TJENESTELEVERANDOR_SHARED_STATUSES.contains(oldRecord.HOT_TjenesteleverandorStatus__c)) {
                    removedFromTjenesteleverandorServiceAppointmentIds.add(sa.Id);
                }
            }
            // Boolean oldHidden = (oldRecord.HOT_DelPol_IsHideRecord__c == true);
            // if (!oldHidden && sa.HOT_DelPol_IsHideRecord__c == true) {
            //     serviceAppointmentsHiddenNow.add(sa.Id);
            // }
        }

        if (serviceAppointmentsWithUpdatedStatusDispatched.size() > 0) {
            recalculateManualSharingFlagOnServiceAppointment(serviceAppointmentsWithUpdatedStatusDispatched);
        }
        // if (!serviceAppointmentsHiddenNow.isEmpty()) {
        //     HOT_ServiceAppointmentsSharingService.removeAccessForHiddenServiceAppointments(
        //         serviceAppointmentsHiddenNow
        //     );
        // }
        HOT_ServiceAppointmentsSharingService.grantAccessToTjenesteleverandorGroup(
            sharedWithTjenesteleverandorServiceAppointmentIds
        );
        HOT_ServiceAppointmentsSharingService.removeAccessFromTjenesteleverandorGroup(
            removedFromTjenesteleverandorServiceAppointmentIds
        );
        if (!tjenesteleverandorAppointmentsWithNewOwner.isEmpty()) {
            if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
                System.enqueueJob(new RestoreTjenesteleverandorShares(tjenesteleverandorAppointmentsWithNewOwner));
            } else {
                update HOT_AssignedResourceAccessHandler.setRecalculateManualSharingFlagOnServiceAppointment(
                    new List<Id>(tjenesteleverandorAppointmentsWithNewOwner)
                );
            }
        }
    }

    private without sharing class RestoreTjenesteleverandorShares implements Queueable {
        private final Set<Id> appointmentIds;

        private RestoreTjenesteleverandorShares(Set<Id> appointmentIds) {
            this.appointmentIds = appointmentIds;
        }

        public void execute(QueueableContext context) {
            Set<Id> eligibleIds = new Map<Id, ServiceAppointment>([
                SELECT Id
                FROM ServiceAppointment
                WHERE
                    Id IN :appointmentIds
                    AND HOT_TjenesteleverandorStatus__c IN :TJENESTELEVERANDOR_SHARED_STATUSES
                    AND HOT_DelPol_IsHideRecord__c = false
                FOR UPDATE
            ]).keySet();
            HOT_ServiceAppointmentsSharingService.grantAccessToTjenesteleverandorGroup(eligibleIds);
        }
    }

    @Future
    private static void recalculateManualSharingFlagOnServiceAppointment(
        List<Id> serviceAppointmentsWithUpdatedStatusDispatched
    ) {
        Map<Id, Id> apppointmentByAssignment = new Map<Id, Id>();
        Map<Id, Id> resourceToAddByAssignment = new Map<Id, Id>();

        List<AssignedResource> arList = [
            SELECT Id, ServiceAppointmentId, ServiceResourceId
            FROM AssignedResource
            WHERE ServiceAppointmentId IN :serviceAppointmentsWithUpdatedStatusDispatched
        ];

        for (AssignedResource ar : arList) {
            apppointmentByAssignment.put(ar.Id, ar.ServiceAppointmentId);
            resourceToAddByAssignment.put(ar.Id, ar.ServiceResourceId);
        }

        if (serviceAppointmentsWithUpdatedStatusDispatched.size() > 0) {
            update HOT_AssignedResourceAccessHandler.setRecalculateManualSharingFlagOnServiceAppointment(
                serviceAppointmentsWithUpdatedStatusDispatched
            );
            HOT_ServiceAppointmentsSharingService.grantAccess(apppointmentByAssignment, resourceToAddByAssignment);
        }
    }
}
