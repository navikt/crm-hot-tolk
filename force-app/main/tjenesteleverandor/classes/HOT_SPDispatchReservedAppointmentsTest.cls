@IsTest
private with sharing class HOT_SPDispatchReservedAppointmentsTest {
    private static final String TEST_USERNAME = 'reserved-dispatch-' + UserInfo.getOrganizationId() + '@test.nav.no';

    @TestSetup
    static void createReservations() {
        configureFslTransitions();
        createDispatcher();

        WorkType workType = HOT_TestDataFactory.createWorkType('Reserved Dispatch');
        insert workType;
        HOT_Request__c request = HOT_TestDataFactory.createRequest('Reserved Dispatch', workType);
        insert request;
        WorkOrder workOrder = HOT_TestDataFactory.createWorkOrder(request, workType);
        insert workOrder;
        WorkOrderLineItem line = HOT_TestDataFactory.createWorkOrderLineItem(workOrder, workType);
        insert line;
        OperatingHours hours = HOT_TestDataFactory.createOperatingHours();
        insert hours;
        ServiceTerritory territory = HOT_TestDataFactory.createServiceTerritory(hours);
        insert territory;

        ServiceResource interpreter = HOT_TestDataFactory.createServiceResource(UserInfo.getUserId());
        interpreter.HOT_IsFreelanceInterpreter__c = true;
        interpreter.HOT_IsEmployedInterpreter__c = false;
        interpreter.HOT_ServiceTerritory__c = territory.Id;
        insert interpreter;
        ServiceTerritoryMember member = HOT_TestDataFactory.createServiceTerritoryMember(interpreter, territory);
        member.EffectiveStartDate = Datetime.now().addDays(-1);
        insert member;

        List<ServiceAppointment> appointments = new List<ServiceAppointment>();
        for (Integer i = 0; i < 4; i++) {
            ServiceAppointment appointment = HOT_TestDataFactory.createServiceAppointment(line);
            appointment.Subject = 'Bulk reservation ' + i;
            appointment.ServiceTerritoryId = territory.Id;
            appointment.EarliestStartTime = Datetime.now().addHours(1 + i * 3);
            appointment.DueDate = appointment.EarliestStartTime.addHours(2);
            appointment.HOT_IsEmployedInterpreter__c = false;
            appointment.HOT_IsReleasedToTjenesteleverandor__c = true;
            appointment.HOT_TjenesteleverandorStatus__c = 'Accepted';
            appointments.add(appointment);
        }
        insert appointments;

        List<AssignedResource> reservations = new List<AssignedResource>();
        for (Integer i = 0; i < 3; i++) {
            reservations.add(HOT_TestDataFactory.createAssignedResource(appointments[i].Id, interpreter.Id));
        }
        insert reservations;

        List<ServiceAppointment> scheduled = new List<ServiceAppointment>();
        for (Integer i = 0; i < appointments.size(); i++) {
            ServiceAppointment appointment = appointments[i];
            scheduled.add(
                new ServiceAppointment(
                    Id = appointment.Id,
                    Status = 'Scheduled',
                    SchedStartTime = appointment.EarliestStartTime,
                    SchedEndTime = appointment.DueDate,
                    HOT_IsReleasedToFreelance__c = i != 2
                )
            );
        }
        update scheduled;
    }

    @IsTest
    static void dispatchesEligibleRowAndLeavesStaleRowsUnchanged() {
        List<ServiceAppointment> appointments = getAppointments();
        Set<Id> appointmentIds = new Map<Id, ServiceAppointment>(appointments).keySet();
        Map<Id, AssignedResource> originalReservations = getReservations(appointmentIds);
        Id eligibleId = appointments[0].Id;
        Id unreleasedId = appointments[2].Id;
        Id unassignedId = appointments[3].Id;
        List<String> selection = new List<String>{ unreleasedId, eligibleId, unassignedId };
        List<HOT_SPDispatchReservedAppointments.Result> results;

        System.runAs(getDispatcher()) {
            Test.startTest();
            results = HOT_SPDispatchReservedAppointments.dispatch(
                new List<HOT_SPDispatchReservedAppointments.Request>{ requestFor(selection) }
            );
            Test.stopTest();
        }

        Assert.areEqual(1, results.size(), 'The action must return one response per request.');
        Assert.areEqual(selection, results[0].resultRecordIds, 'Results must preserve selection order.');
        Assert.areEqual(new List<String>{ 'NOT_ELIGIBLE', 'DISPATCHED', 'NOT_ELIGIBLE' }, results[0].resultCodes);
        Assert.areEqual(3, results[0].resultMessages.size());
        Assert.areEqual(1, results[0].dispatchedCount);
        String firstFailure = appointments[2].AppointmentNumber + ' - ' + results[0].resultMessages[0];
        String secondFailure = appointments[3].AppointmentNumber + ' - ' + results[0].resultMessages[2];
        Assert.areEqual(
            firstFailure + '\n' + secondFailure,
            results[0].failedAppointmentsText,
            'The summary must pair each ineligible appointment number with its message in input order.'
        );
        List<ServiceAppointment> actual = getAppointments();
        Assert.areEqual('Dispatched', actual[0].Status);
        Assert.isTrue(actual[0].HOT_IsReleasedToFreelance__c);
        Assert.areEqual(appointments[0].SchedEndTime, actual[0].SchedEndTime);
        Assert.areEqual(appointments[0].HOT_ServiceResource__c, actual[0].HOT_ServiceResource__c);
        Assert.areEqual(appointments[0].HOT_AssignedResourceId__c, actual[0].HOT_AssignedResourceId__c);
        Assert.areEqual('Scheduled', actual[2].Status);
        Assert.isFalse(actual[2].HOT_IsReleasedToFreelance__c);
        Assert.areEqual('Scheduled', actual[3].Status);
        Assert.areEqual(originalReservations, getReservations(appointmentIds), 'Reservations must not be changed.');
    }

    @IsTest
    static void dispatchesDistinctReservationsAcrossRequestsOnlyOnce() {
        List<ServiceAppointment> appointments = getAppointments();
        String firstId = String.valueOf(appointments[0].Id);
        String secondId = String.valueOf(appointments[1].Id);
        List<HOT_SPDispatchReservedAppointments.Result> results;

        System.runAs(getDispatcher()) {
            Test.startTest();
            results = HOT_SPDispatchReservedAppointments.dispatch(
                new List<HOT_SPDispatchReservedAppointments.Request>{
                    requestFor(new List<String>{ firstId, firstId.substring(0, 15) }),
                    requestFor(new List<String>{ secondId }),
                    requestFor(new List<String>{ firstId })
                }
            );
            Test.stopTest();
        }

        Assert.areEqual(3, results.size(), 'Each request must get its own result.');
        Assert.areEqual(1, results[0].dispatchedCount, 'A duplicate must not increase the dispatched count.');
        Assert.areEqual(
            new List<String>{ 'DISPATCHED', 'DUPLICATE' },
            results[0].resultCodes,
            'The 15-character form of the same ID must be treated as a duplicate.'
        );
        Assert.areEqual(
            appointments[0].AppointmentNumber + ' - Oppdraget er allerede valgt.',
            results[0].failedAppointmentsText,
            'A 15-character duplicate must display the appointment number.'
        );
        Assert.areEqual(1, results[1].dispatchedCount, 'The second reservation must still be dispatched.');
        Assert.areEqual(new List<String>{ 'DISPATCHED' }, results[1].resultCodes, 'The second request must succeed.');
        Assert.isNull(results[1].failedAppointmentsText, 'A successful-only request must have no failure text.');
        Assert.areEqual(0, results[2].dispatchedCount, 'A duplicate-only request must dispatch nothing.');
        Assert.areEqual(new List<String>{ 'DUPLICATE' }, results[2].resultCodes, 'Deduplication must span requests.');
        Assert.areEqual(
            appointments[0].AppointmentNumber + ' - Oppdraget er allerede valgt.',
            results[2].failedAppointmentsText,
            'The duplicate-only request must include its own failure text.'
        );
        List<ServiceAppointment> actual = getAppointments();
        Assert.areEqual('Dispatched', actual[0].Status);
        Assert.areEqual('Dispatched', actual[1].Status);
    }

    @IsTest
    static void returnsOrderedResultsForInvalidIdsWithoutQueryOrDml() {
        String wrongTypeId = UserInfo.getUserId();
        List<String> invalidIds = new List<String>{ '<b>not\r\nan-id</b>', wrongTypeId, null };
        HOT_SPDispatchReservedAppointments.Result result;

        System.runAs(getDispatcher()) {
            Test.startTest();
            result = HOT_SPDispatchReservedAppointments.dispatch(
                new List<HOT_SPDispatchReservedAppointments.Request>{ requestFor(invalidIds) }
            )[0];
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Test.stopTest();
        }

        Assert.areEqual(invalidIds, result.resultRecordIds);
        Assert.areEqual(new List<String>{ 'INVALID_ID', 'INVALID_ID', 'INVALID_ID' }, result.resultCodes);
        Assert.areEqual(0, result.dispatchedCount);
        Assert.areEqual(
            '&lt;b&gt;not  an-id&lt;/b&gt; - Ugyldig oppdrag.\n' +
                wrongTypeId +
                ' - Ugyldig oppdrag.\n' +
                '(mangler ID) - Ugyldig oppdrag.',
            result.failedAppointmentsText,
            'Invalid IDs must stay in order without rendering HTML; missing IDs need a placeholder.'
        );
    }

    @IsTest
    static void returnsResponseForEmptySelection() {
        List<HOT_SPDispatchReservedAppointments.Result> results;
        System.runAs(getDispatcher()) {
            Test.startTest();
            results = HOT_SPDispatchReservedAppointments.dispatch(
                new List<HOT_SPDispatchReservedAppointments.Request>{ requestFor(new List<String>()) }
            );
            Test.stopTest();
        }

        Assert.areEqual(1, results.size());
        Assert.areEqual(
            'Velg oppdrag som skal tildeles.',
            results[0].failedAppointmentsText,
            'Finalization must preserve the empty-selection message.'
        );
        Assert.isTrue(results[0].resultCodes.isEmpty());
        Assert.areEqual(0, results[0].dispatchedCount);
    }

    private static HOT_SPDispatchReservedAppointments.Request requestFor(List<String> recordIds) {
        HOT_SPDispatchReservedAppointments.Request request = new HOT_SPDispatchReservedAppointments.Request();
        request.recordIds = recordIds;
        return request;
    }

    private static User getDispatcher() {
        return [SELECT Id FROM User WHERE Username = :TEST_USERNAME LIMIT 1];
    }

    private static void createDispatcher() {
        Profile adminProfile = [
            SELECT Id
            FROM Profile
            WHERE Name IN ('System Administrator', 'Systemadministrator')
            LIMIT 1
        ];
        User dispatcher = HOT_TestDataFactory.createUser('ReservedDispatch', adminProfile);
        dispatcher.Username = TEST_USERNAME;
        dispatcher.Alias = 'resdisp';
        dispatcher.CommunityNickname = 'resdispatch' + UserInfo.getOrganizationId();
        dispatcher.LanguageLocaleKey = 'en_US';
        PermissionSet hotAdmin = [SELECT Id FROM PermissionSet WHERE Name = 'HOT_Admin' LIMIT 1];
        MyTriggers.disable(UserPermissionSetAssignmentHandler.class);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert dispatcher;
            insert new PermissionSetAssignment(AssigneeId = dispatcher.Id, PermissionSetId = hotAdmin.Id);
        }
    }

    private static List<ServiceAppointment> getAppointments() {
        return [
            SELECT
                Id,
                Status,
                SchedEndTime,
                AppointmentNumber,
                HOT_IsReleasedToFreelance__c,
                HOT_ServiceResource__c,
                HOT_AssignedResourceId__c
            FROM ServiceAppointment
            WHERE Subject LIKE 'Bulk reservation %'
            ORDER BY Subject
        ];
    }

    private static Map<Id, AssignedResource> getReservations(Set<Id> appointmentIds) {
        return new Map<Id, AssignedResource>(
            [
                SELECT Id, ServiceAppointmentId, ServiceResourceId
                FROM AssignedResource
                WHERE ServiceAppointmentId IN :appointmentIds
            ]
        );
    }

    private static void configureFslTransitions() {
        Type stubType = Type.forName('FSL_TestStub');
        if (stubType != null) {
            Callable stub = (Callable) stubType.newInstance();
            stub.call(
                'addStatusTransition',
                new Map<String, Object>{ 'fromStatus' => 'None', 'toStatus' => 'Scheduled' }
            );
            stub.call(
                'addStatusTransition',
                new Map<String, Object>{ 'fromStatus' => 'Scheduled', 'toStatus' => 'Dispatched' }
            );
        }
    }
}
