@IsTest
private class HOT_TjenesteleverandorListControllerTest {
    private static final String TEST_USERNAME =
        'tjenesteleverandor-list-' +
        UserInfo.getOrganizationId() +
        '@test.nav.no';

    @TestSetup
    static void createAppointments() {
        createTestUser();

        WorkType workType = HOT_TestDataFactory.createWorkType('supplier list');
        insert workType;
        HOT_Request__c request = HOT_TestDataFactory.createRequest('supplier list', workType);
        insert request;
        WorkOrder workOrder = HOT_TestDataFactory.createWorkOrder(request, workType);
        insert workOrder;
        WorkOrderLineItem workOrderLineItem = HOT_TestDataFactory.createWorkOrderLineItem(workOrder, workType);
        insert workOrderLineItem;

        List<ServiceAppointment> appointments = new List<ServiceAppointment>();
        for (Integer index = 0; index < 2; index++) {
            ServiceAppointment appointment = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
            appointments.add(appointment);
        }
        insert appointments;
        for (ServiceAppointment appointment : appointments) {
            appointment.Status = 'None';
            appointment.HOT_IsReleasedToTjenesteleverandor__c = true;
            appointment.HOT_TjenesteleverandorStatus__c = 'Transferred';
        }
        update appointments;

        appointments[1].HOT_TjenesteleverandorStatus__c = 'Accepted';
        update appointments[1];
    }

    private static void createTestUser() {
        // USER_MODE keeps the running user's original FLS context in CI, so execute as a newly permissioned user.
        Profile profile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User testUser = HOT_TestDataFactory.createUser('TLList', profile);
        testUser.Username = TEST_USERNAME;
        testUser.Alias = 'tllist';
        testUser.CommunityNickname = 'tllist' + UserInfo.getOrganizationId();
        testUser.LanguageLocaleKey = 'en_US';
        PermissionSet permissionSet = [SELECT Id FROM PermissionSet WHERE Name = 'HOT_Admin' LIMIT 1];

        myTriggers.disable(UserPermissionSetAssignmentHandler.class);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert testUser;
            insert new PermissionSetAssignment(AssigneeId = testUser.Id, PermissionSetId = permissionSet.Id);
        }
    }

    private static User getTestUser() {
        return [SELECT Id FROM User WHERE Username = :TEST_USERNAME LIMIT 1];
    }

    private static List<ServiceAppointment> getTransferredAppointmentsAsTestUser() {
        List<ServiceAppointment> appointments;
        System.runAs(getTestUser()) {
            appointments = HOT_TjenesteleverandorListController.getTransferredServiceAppointments();
        }
        return appointments;
    }

    private static List<ServiceAppointment> getAcceptedAppointmentsAsTestUser() {
        List<ServiceAppointment> appointments;
        System.runAs(getTestUser()) {
            appointments = HOT_TjenesteleverandorListController.getAcceptedServiceAppointments();
        }
        return appointments;
    }

    @IsTest
    static void returnsNoHistoryWithoutRecordedRelease() {
        ServiceAppointment appointment = [
            SELECT Id
            FROM ServiceAppointment
            WHERE HOT_IsReleasedToTjenesteleverandor__c = TRUE
            LIMIT 1
        ];

        System.runAs(getTestUser()) {
            Assert.isTrue(
                HOT_ServiceAppointmentHistoryController.getServiceAppointmentHistory(appointment.Id).isEmpty(),
                'A released appointment without a field history cutoff must not return any history'
            );
        }
    }

    @IsTest
    static void rejectsAnIdThatIsNotForAnAppointment() {
        try {
            HOT_ServiceAppointmentHistoryController.getServiceAppointmentHistory(UserInfo.getUserId());
        } catch (AuraHandledException expected) {
            return;
        }
        Assert.fail('An ID for a different object must be rejected');
    }

    @IsTest
    static void assignmentHistoryRequiresServiceProviderPermission() {
        Id appointmentId = getAppointmentIds()[0];
        Boolean denied = false;
        System.runAs(getTestUser()) {
            Test.startTest();
            try {
                HOT_ServiceAppointmentHistoryController.getHistoricallyAssignedResources(appointmentId);
            } catch (AuraHandledException expected) {
                denied = true;
            }
            Test.stopTest();
        }
        Assert.isTrue(denied, 'Appointment and HAR access alone must not grant service provider history access.');
    }

    @IsTest
    static void assignmentHistoryIsEmptyWithoutRecordedRelease() {
        Id appointmentId = getAppointmentIds()[0];
        User testUser = getUserWithAssignmentHistoryPermission();

        List<HOT_ServiceProviderAssignmentHistoryRow> rows;
        System.runAs(testUser) {
            Test.startTest();
            rows = HOT_ServiceAppointmentHistoryController.getHistoricallyAssignedResources(appointmentId);
            Test.stopTest();
        }
        Assert.isTrue(rows.isEmpty(), 'The current release flag is not sufficient without a recorded boundary.');
    }

    @IsTest
    static void historyIsEmptyWhenAppointmentDoesNotExist() {
        Id missingId = Id.valueOf(ServiceAppointment.SObjectType.getDescribe().getKeyPrefix() + '000000000000');
        User testUser = getUserWithAssignmentHistoryPermission();
        List<HOT_ServiceProviderAssignmentHistoryRow> assignments;
        List<HOT_ServiceAppointmentHistoryRow> history;

        System.runAs(testUser) {
            Test.startTest();
            assignments = HOT_ServiceAppointmentHistoryController.getHistoricallyAssignedResources(missingId);
            history = HOT_ServiceAppointmentHistoryController.getServiceAppointmentHistory(missingId);
            Test.stopTest();
        }
        Assert.isTrue(assignments.isEmpty(), 'A valid appointment ID without a matching record must return no events.');
        Assert.isTrue(history.isEmpty(), 'The existing history endpoint must also return no events.');
    }

    private static User getUserWithAssignmentHistoryPermission() {
        User testUser = getTestUser();
        PermissionSet serviceProviderPermission = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'HOT_Tolk_Tjenesteleverandor_Admin'
        ];
        insert new PermissionSetAssignment(AssigneeId = testUser.Id, PermissionSetId = serviceProviderPermission.Id);
        return testUser;
    }

    @IsTest
    static void releasedAssignmentHistoryKeepsEveryEventInCreationOrder() {
        List<Id> appointmentIds = getAppointmentIds();
        Datetime startAt = System.now().addDays(-2);
        User testUser = getTestUser();
        System.runAs(testUser) {
            HOT_TestDataFactory.ensureFieldServicePermission(testUser);
        }
        List<HOT_HistoricallyAssignedResource__c> expected = insertReleasedAssignmentEvents(
            appointmentIds,
            startAt,
            testUser.Id
        );
        List<HOT_ServiceAppointmentHistoryController.ReleaseChange> changes = new List<HOT_ServiceAppointmentHistoryController.ReleaseChange>{
            new HOT_ServiceAppointmentHistoryController.ReleaseChange(null, startAt, 'true')
        };

        System.runAs(testUser) {
            Test.startTest();
            List<HOT_ServiceProviderAssignmentHistoryRow> rows = getAssignmentRows(appointmentIds[0], true, changes);
            Test.stopTest();
            Assert.areEqual(3, rows.size(), 'Only the three events from this appointment after release are visible.');
            assertAssignmentRows(expected, rows);
        }
    }

    @IsTest
    static void withdrawnAssignmentHistoryEndsStrictlyBeforeWithdrawal() {
        Id appointmentId = getAppointmentIds()[0];
        Datetime startAt = System.now().addDays(-2);
        Datetime endAt = startAt.addHours(2);
        List<HOT_HistoricallyAssignedResource__c> events = insertAssignmentEvents(
            appointmentId,
            null,
            new List<Datetime>{ startAt, startAt.addHours(1), endAt, endAt.addSeconds(1) }
        );
        List<HOT_ServiceAppointmentHistoryController.ReleaseChange> changes = new List<HOT_ServiceAppointmentHistoryController.ReleaseChange>{
            new HOT_ServiceAppointmentHistoryController.ReleaseChange(null, endAt, 'false'),
            new HOT_ServiceAppointmentHistoryController.ReleaseChange(null, startAt, 'true')
        };

        Test.startTest();
        List<HOT_ServiceProviderAssignmentHistoryRow> rows = getAssignmentRows(appointmentId, false, changes);
        Test.stopTest();
        Assert.areEqual(1, rows.size(), 'Only the event strictly inside the last period is visible.');
        Assert.areEqual(events[1].Id, rows[0].id, 'Neither boundary nor events outside the period may be shown.');
    }

    @IsTest
    static void assignmentHistoryFailsClosedWhenReleaseAndPriorWithdrawalShareTimestamp() {
        Id appointmentId = getAppointmentIds()[0];
        Datetime startAt = System.now().addDays(-2);
        insertAssignmentEvents(appointmentId, null, new List<Datetime>{ startAt.addSeconds(1) });
        List<HOT_ServiceAppointmentHistoryController.ReleaseChange> changes = new List<HOT_ServiceAppointmentHistoryController.ReleaseChange>{
            new HOT_ServiceAppointmentHistoryController.ReleaseChange(null, startAt, 'true'),
            new HOT_ServiceAppointmentHistoryController.ReleaseChange(null, startAt, 'false')
        };

        Test.startTest();
        List<HOT_ServiceProviderAssignmentHistoryRow> rows = getAssignmentRows(appointmentId, true, changes);
        Test.stopTest();
        Assert.isTrue(rows.isEmpty(), 'Tied transitions do not establish an unambiguous period for assignment events.');
    }

    private static List<Id> getAppointmentIds() {
        return new List<Id>(new Map<Id, ServiceAppointment>([SELECT Id FROM ServiceAppointment LIMIT 2]).keySet());
    }

    // Field audit rows are not generated in Apex tests. Exercise the real period calculation and HAR query
    // with synthetic release transitions and inserted HAR records.
    private static List<HOT_ServiceProviderAssignmentHistoryRow> getAssignmentRows(
        Id appointmentId,
        Boolean released,
        List<HOT_ServiceAppointmentHistoryController.ReleaseChange> changes
    ) {
        return HOT_ServiceAppointmentHistoryController.getAssignmentEvents(
            appointmentId,
            HOT_ServiceAppointmentHistoryController.calculateReleasePeriod(released, changes)
        );
    }

    private static List<HOT_HistoricallyAssignedResource__c> insertReleasedAssignmentEvents(
        List<Id> appointmentIds,
        Datetime startAt,
        Id userId
    ) {
        ServiceResource resource = HOT_TestDataFactory.createServiceResource(userId);
        insert resource;
        Datetime earlier = startAt.addHours(1);
        Datetime later = startAt.addHours(2);
        insertAssignmentEvents(appointmentIds[1], resource.Id, new List<Datetime>{ earlier });
        List<HOT_HistoricallyAssignedResource__c> events = insertAssignmentEvents(
            appointmentIds[0],
            resource.Id,
            new List<Datetime>{ later, earlier, startAt, earlier, startAt.addSeconds(-1) }
        );
        Set<Id> expectedEventIds = new Set<Id>{ events[0].Id, events[1].Id, events[3].Id };
        return [
            SELECT Id, Name, Status__c, StatusComment__c, CreatedDate, ServiceResource__r.Name
            FROM HOT_HistoricallyAssignedResource__c
            WHERE Id IN :expectedEventIds
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    private static List<HOT_HistoricallyAssignedResource__c> insertAssignmentEvents(
        Id appointmentId,
        Id resourceId,
        List<Datetime> timestamps
    ) {
        List<HOT_HistoricallyAssignedResource__c> events = new List<HOT_HistoricallyAssignedResource__c>();
        for (Integer index = 0; index < timestamps.size(); index++) {
            events.add(
                new HOT_HistoricallyAssignedResource__c(
                    ServiceAppointment__c = appointmentId,
                    ServiceResource__c = resourceId,
                    Status__c = 'Fjernet',
                    StatusComment__c = 'Hendelse ' + index
                )
            );
        }
        insert events;
        for (Integer index = 0; index < timestamps.size(); index++) {
            Test.setCreatedDate(events[index].Id, timestamps[index]);
        }
        return events;
    }

    private static void assertAssignmentRows(
        List<HOT_HistoricallyAssignedResource__c> expected,
        List<HOT_ServiceProviderAssignmentHistoryRow> rows
    ) {
        for (Integer index = 0; index < expected.size(); index++) {
            HOT_HistoricallyAssignedResource__c entry = expected[index];
            HOT_ServiceProviderAssignmentHistoryRow row = rows[index];
            Assert.areEqual(entry.Id, row.id, 'Order by CreatedDate and then by Id for tied events.');
            Assert.areEqual(entry.Name, row.name, 'Show the HAR name, not the record ID.');
            Assert.areEqual(entry.ServiceResource__r.Name, row.resourceName, 'Show the readable resource name.');
            Assert.areEqual(entry.Status__c, row.status, 'Return the event status.');
            Assert.areEqual(entry.StatusComment__c, row.statusComment, 'Return the comment for this event.');
            Assert.areEqual(entry.CreatedDate, row.createdDate, 'Return the creation timestamp.');
        }
    }

    @IsTest
    static void returnsTransferredAppointmentsCount() {
        Integer count;
        System.runAs(getTestUser()) {
            System.Test.startTest();
            count = HOT_TjenesteleverandorListController.getTransferredServiceAppointmentsCount();
            System.Test.stopTest();
        }

        Assert.areEqual(1, count, 'Only the transferred appointment should be counted');
    }

    @IsTest
    static void excludesReleasedAppointmentsFromTransferredListAndCount() {
        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentStatusHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentAccessHandler.class);
        WorkOrderLineItem workOrderLineItem = [SELECT Id FROM WorkOrderLineItem LIMIT 1];
        ServiceAppointment transferredAppointment = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
        transferredAppointment.Status = 'Released to Freelance';
        transferredAppointment.HOT_TjenesteleverandorStatus__c = 'Transferred';
        transferredAppointment.HOT_IsReleasedToTjenesteleverandor__c = true;
        transferredAppointment.HOT_IsReleasedToFreelance__c = true;
        insert transferredAppointment;

        System.runAs(getTestUser()) {
            System.Test.startTest();
            Assert.areEqual(1, HOT_TjenesteleverandorListController.getTransferredServiceAppointmentsCount());
            Assert.areEqual(1, HOT_TjenesteleverandorListController.getTransferredServiceAppointments().size());
            System.Test.stopTest();
        }
    }

    @IsTest
    static void returnsOnlyTransferredAppointments() {
        System.Test.startTest();
        List<ServiceAppointment> appointments = getTransferredAppointmentsAsTestUser();
        System.Test.stopTest();

        Assert.areEqual(1, appointments.size(), 'Only the transferred appointment should be returned');
        Assert.areEqual(
            'Transferred',
            appointments[0].HOT_TjenesteleverandorStatus__c,
            'The transferred list should contain transferred appointments'
        );
        Assert.isNotNull(
            appointments[0].HOT_TjenesteleverandorDeadline__c,
            'The transferred list should include the supplier response deadline'
        );
        Assert.areEqual(
            false,
            appointments[0].HOT_IsOtherEconomicProvicer__c,
            'The list should expose the Service Appointment formula without request-owner data'
        );
        Assert.isNotNull(
            appointments[0].AppointmentNumber,
            'The list should use the standard appointment number instead of its duplicate formula'
        );
    }

    @IsTest
    static void returnsOnlyAcceptedSA() {
        System.Test.startTest();
        List<ServiceAppointment> appointments = getAcceptedAppointmentsAsTestUser();
        System.Test.stopTest();

        Assert.areEqual(1, appointments.size(), 'Only the accepted appointment should be returned');
        Assert.areEqual(
            'Accepted',
            appointments[0].HOT_TjenesteleverandorStatus__c,
            'The accepted list should contain accepted appointments'
        );
        Assert.isNotNull(
            appointments[0].HOT_TjenesteleverandorAcceptDate__c,
            'The accepted list should include the acceptance time'
        );
        Assert.areEqual(
            false,
            appointments[0].HOT_IsOtherEconomicProvicer__c,
            'The list should expose the Service Appointment formula without request-owner data'
        );
        Assert.isNotNull(
            appointments[0].AppointmentNumber,
            'The list should use the standard appointment number instead of its duplicate formula'
        );
    }

    @IsTest
    static void returnsSAWithReleasedStatus() {
        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentStatusHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentAccessHandler.class);
        WorkOrderLineItem workOrderLineItem = [SELECT Id FROM WorkOrderLineItem LIMIT 1];
        ServiceAppointment acceptedAppointment = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
        acceptedAppointment.Status = 'Released to Freelance';
        acceptedAppointment.HOT_TjenesteleverandorStatus__c = 'Accepted';
        acceptedAppointment.HOT_IsReleasedToTjenesteleverandor__c = true;
        acceptedAppointment.HOT_IsReleasedToFreelance__c = true;
        insert acceptedAppointment;

        List<ServiceAppointment> appointments;
        System.runAs(getTestUser()) {
            System.Test.startTest();
            appointments = HOT_TjenesteleverandorListController.getReleasedServiceAppointments();
            System.Test.stopTest();
        }

        Assert.areEqual(1, appointments.size(), 'Only accepted appointments released to freelance should be returned');
        for (ServiceAppointment appointment : appointments) {
            Assert.areEqual(
                'Accepted',
                appointment.HOT_TjenesteleverandorStatus__c,
                'The released list should exclude transferred appointments'
            );
            Assert.areEqual(
                'Released to Freelance',
                appointment.Status,
                'The released list should contain only SA status Released to Freelance'
            );
        }
    }

    private static List<ServiceAppointment> prepareReleaseAppointments() {
        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentStatusHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentAccessHandler.class);
        List<ServiceAppointment> appointments = [SELECT Id FROM ServiceAppointment LIMIT 2];
        for (ServiceAppointment appointment : appointments) {
            appointment.Status = 'None';
            appointment.HOT_IsReleasedToTjenesteleverandor__c = true;
            appointment.HOT_DeadlineDate__c = Date.today().addDays(1);
            appointment.HOT_FreelanceSubject__c = 'Release test';
        }
        update appointments;
        List<ServiceAppointment> acceptedAppointments = new List<ServiceAppointment>();
        for (ServiceAppointment appointment : appointments) {
            acceptedAppointments.add(
                new ServiceAppointment(Id = appointment.Id, HOT_TjenesteleverandorStatus__c = 'Accepted')
            );
        }
        update acceptedAppointments;
        for (ServiceAppointment appointment : [
            SELECT Status, HOT_TjenesteleverandorStatus__c, HOT_IsReleasedToTjenesteleverandor__c
            FROM ServiceAppointment
        ]) {
            Assert.areEqual('None', appointment.Status);
            Assert.areEqual('Accepted', appointment.HOT_TjenesteleverandorStatus__c);
            Assert.isTrue(appointment.HOT_IsReleasedToTjenesteleverandor__c);
        }
        return appointments;
    }

    @IsTest
    static void releasesSelectedAppointmentsTogether() {
        List<ServiceAppointment> appointments = prepareReleaseAppointments();
        myTriggers.enable(HOT_ServiceAppointmentHandler.class);
        for (ServiceAppointment appointment : appointments) {
            appointment.HOT_FreelanceSubject__c = 'Updated release subject';
            appointment.HOT_DeadlineDate__c = Date.today().addDays(2);
        }
        System.runAs(getTestUser()) {
            Type testStubType = Type.forName('FSL_TestStub');
            if (testStubType != null) {
                Callable testStub = (Callable) testStubType.newInstance();
                testStub.call(
                    'addStatusTransition',
                    new Map<String, Object>{ 'fromStatus' => 'None', 'toStatus' => 'Released to Freelance' }
                );
            }
            System.Test.startTest();
            HOT_TjenesteleverandorReleaseService.releaseServiceAppointments(appointments);
            System.Test.stopTest();
        }
        for (ServiceAppointment appointment : [
            SELECT Id, Status, HOT_DeadlineDate__c, HOT_FreelanceSubject__c
            FROM ServiceAppointment
            WHERE Id IN :appointments
        ]) {
            Assert.areEqual('Released to Freelance', appointment.Status, 'Selected appointment: ' + appointment.Id);
            Assert.areEqual(Date.today().addDays(2), appointment.HOT_DeadlineDate__c);
            Assert.areEqual('Updated release subject', appointment.HOT_FreelanceSubject__c);
        }
    }

    @IsTest
    static void rejectsEntireReleaseWhenAnAppointmentIsNoLongerEligible() {
        List<ServiceAppointment> appointments = prepareReleaseAppointments();
        update new ServiceAppointment(Id = appointments[1].Id, Status = 'Scheduled');
        System.runAs(getTestUser()) {
            System.Test.startTest();
            try {
                HOT_TjenesteleverandorReleaseService.releaseServiceAppointments(appointments);
                Assert.fail('A changed appointment must prevent the entire release');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
            System.Test.stopTest();
        }
        Assert.areEqual(0, [SELECT COUNT() FROM ServiceAppointment WHERE Status = 'Released to Freelance']);
    }

    @IsTest
    static void rejectsReleaseWithMissingRequiredFields() {
        List<ServiceAppointment> appointments = prepareReleaseAppointments();
        appointments[1].HOT_DeadlineDate__c = null;
        System.runAs(getTestUser()) {
            System.Test.startTest();
            try {
                HOT_TjenesteleverandorReleaseService.releaseServiceAppointments(appointments);
                Assert.fail('Every appointment must have a deadline');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
            System.Test.stopTest();
        }
        Assert.areEqual(0, [SELECT COUNT() FROM ServiceAppointment WHERE Status = 'Released to Freelance']);
    }

    @IsTest
    static void returnsOnlyFinishedAcceptedSA() {
        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentStatusHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentAccessHandler.class);

        WorkOrderLineItem workOrderLineItem = [SELECT Id FROM WorkOrderLineItem LIMIT 1];
        List<ServiceAppointment> finishedAppointments = new List<ServiceAppointment>();
        Set<String> finishedStatuses = new Set<String>{ 'Completed', 'Cannot Complete', 'Canceled', 'Annul' };
        for (String appointmentStatus : finishedStatuses) {
            ServiceAppointment appointment = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
            appointment.Status = appointmentStatus;
            appointment.HOT_TjenesteleverandorStatus__c = 'Accepted';
            appointment.HOT_IsReleasedToTjenesteleverandor__c = true;
            appointment.HOT_IsReleasedToFreelance__c = true;
            finishedAppointments.add(appointment);
        }
        insert finishedAppointments;

        ServiceAppointment transferredAppointment = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
        transferredAppointment.Status = 'Completed';
        transferredAppointment.HOT_TjenesteleverandorStatus__c = 'Transferred';
        transferredAppointment.HOT_IsReleasedToTjenesteleverandor__c = true;
        transferredAppointment.HOT_IsReleasedToFreelance__c = true;
        insert transferredAppointment;

        Set<Id> expectedIds = new Map<Id, ServiceAppointment>(finishedAppointments).keySet();
        List<ServiceAppointment> appointments;
        System.runAs(getTestUser()) {
            System.Test.startTest();
            appointments = HOT_TjenesteleverandorListController.getFinishedServiceAppointments();
            System.Test.stopTest();
        }

        Assert.areEqual(4, appointments.size(), 'All four finished statuses should be returned');
        Assert.areEqual(
            expectedIds,
            new Map<Id, ServiceAppointment>(appointments).keySet(),
            'Exclude transferred appointments and accepted appointments that are still active'
        );
        for (ServiceAppointment appointment : appointments) {
            Assert.areEqual('Accepted', appointment.HOT_TjenesteleverandorStatus__c);
            Assert.isNotNull(appointment.AppointmentNumber);
        }
    }
}
