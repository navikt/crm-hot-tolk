@IsTest
private class HOT_SPServiceResourceControllerTest {
    @TestSetup
    static void makeData() {
        List<Skill> skills = [
            SELECT Id, MasterLabel
            FROM Skill
            WHERE DeveloperName = 'Tegnspraktolk'
        ];

        if (skills.isEmpty()) {
            skills = (List<Skill>) Test.loadData(Skill.SObjectType, 'TegnspraktolkSkill');
        }

        System.runAs(new User(Id = UserInfo.getUserId())) {
            ServiceResource sr = HOT_TestDataFactory.createServiceResource(UserInfo.getUserId());
            insert sr;

            ServiceResourceSkill srs = HOT_TestDataFactory.createServiceResourceSkill(sr, skills[0]);
            insert srs;
        }
    }

    @isTest
    static void getServiceResourceDetailsReturnsSRObject() {
        ServiceResource sr = [SELECT Id FROM ServiceResource LIMIT 1];

        ServiceResource output = HOT_SPServiceResourceController.getServiceResourceDetails(sr.Id);
        Assert.areNotEqual(null, output);
    }

    @isTest
    static void getServiceResourceSkillsReturnsSkillsList() {
        ServiceResource sr = [SELECT Id FROM ServiceResource LIMIT 1];
        List<ServiceResourceSkill> skills = HOT_SPServiceResourceController.getServiceResourceSkills(sr.Id);
        Assert.areNotEqual(null, skills);
    }

    @IsTest
    static void returnsEligibleAppointmentsWithLatestPermittedStartFirst() {
        ServiceResource resource = [SELECT Id FROM ServiceResource LIMIT 1];
        WorkType workType = HOT_TestDataFactory.createWorkType('Service resource appointment list');
        insert workType;
        HOT_Request__c request = HOT_TestDataFactory.createRequest('Service resource appointment list', workType);
        insert request;
        WorkOrder workOrder = HOT_TestDataFactory.createWorkOrder(request, workType);
        insert workOrder;
        WorkOrderLineItem lineItem = HOT_TestDataFactory.createWorkOrderLineItem(workOrder, workType);
        insert lineItem;

        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentStatusHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentAccessHandler.class);
        ServiceAppointment older = createAppointment(lineItem, resource.Id, 'Completed', true);
        ServiceAppointment newer = createAppointment(lineItem, resource.Id, 'Completed', true);
        newer.EarliestStartTime = Datetime.newInstance(Date.today().addDays(2), Time.newInstance(9, 0, 0, 0));
        newer.DueDate = newer.EarliestStartTime.addHours(2);
        newer.Subject = 'Nyeste oppdrag';
        insert new List<ServiceAppointment>{
            older,
            newer,
            createAppointment(lineItem, resource.Id, 'Completed', false),
            createAppointment(lineItem, null, 'Completed', true),
            createAppointment(lineItem, resource.Id, 'None', true)
        };

        List<ServiceAppointment> results = HOT_SPServiceResourceController.getServiceResourceAppointments(resource.Id);
        Assert.areEqual(2, results.size());
        Assert.areEqual(newer.Id, results[0].Id);
        Assert.areEqual(newer.EarliestStartTime, results[0].EarliestStartTime);
        Assert.areEqual(newer.Subject, results[0].Subject);
        Assert.areEqual(newer.DueDate, results[0].DueDate);
        Assert.areEqual(older.Id, results[1].Id);
        Assert.isTrue(HOT_SPServiceResourceController.getServiceResourceAppointments(null).isEmpty());
    }

    @IsTest
    static void returnsNonRejectedWageClaimsRegardlessOfAppointmentRelease() {
        ServiceResource resource = [SELECT Id FROM ServiceResource LIMIT 1];
        WorkOrderLineItem lineItem = createLineItem('Service resource wage claims');
        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentStatusHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentAccessHandler.class);
        ServiceAppointment released = createAppointment(lineItem, resource.Id, 'Completed', true);
        ServiceAppointment unreleased = createAppointment(lineItem, resource.Id, 'Completed', false);
        insert new List<ServiceAppointment>{ released, unreleased };

        HOT_WageClaim__c older = HOT_TestDataFactory.createWageClaim(resource);
        older.ServiceAppointment__c = released.Id;
        older.Type__c = 'Claim on Wage';
        older.Status__c = null;
        older.Reason__c = null;
        HOT_WageClaim__c newer = HOT_TestDataFactory.createWageClaim(resource);
        newer.ServiceAppointment__c = released.Id;
        newer.Type__c = 'Claim on Wage';
        newer.Status__c = null;
        newer.Reason__c = 'Cancelled';
        newer.StartTime__c = older.StartTime__c.addDays(1);
        newer.EndTime__c = older.EndTime__c.addDays(1);
        HOT_WageClaim__c rejected = HOT_TestDataFactory.createWageClaim(resource);
        rejected.ServiceAppointment__c = released.Id;
        rejected.Type__c = 'Claim on Wage';
        rejected.Status__c = 'Rejected';
        HOT_WageClaim__c availability = HOT_TestDataFactory.createWageClaim(resource);
        availability.ServiceAppointment__c = released.Id;
        availability.Type__c = 'Available on Wage';
        HOT_WageClaim__c unreleasedClaim = HOT_TestDataFactory.createWageClaim(resource);
        unreleasedClaim.ServiceAppointment__c = unreleased.Id;
        unreleasedClaim.Type__c = 'Claim on Wage';
        unreleasedClaim.Status__c = null;
        unreleasedClaim.StartTime__c = older.StartTime__c.addDays(-1);
        unreleasedClaim.EndTime__c = older.EndTime__c.addDays(-1);
        HOT_WageClaim__c unlinkedClaim = HOT_TestDataFactory.createWageClaim(resource);
        unlinkedClaim.Type__c = 'Claim on Wage';
        unlinkedClaim.Status__c = null;
        unlinkedClaim.StartTime__c = older.StartTime__c.addDays(-2);
        unlinkedClaim.EndTime__c = older.EndTime__c.addDays(-2);
        insert new List<HOT_WageClaim__c>{ older, newer, rejected, availability, unreleasedClaim, unlinkedClaim };

        List<HOT_WageClaim__c> results = HOT_SPServiceResourceController.getServiceResourceWageClaims(resource.Id);
        Assert.areEqual(4, results.size());
        Assert.areEqual(newer.Id, results[0].Id);
        Assert.areEqual(newer.StartTime__c, results[0].StartTime__c);
        Assert.areEqual(newer.EndTime__c, results[0].EndTime__c);
        Assert.isNotNull(results[0].Reason__c);
        Assert.areEqual(older.Id, results[1].Id);
        Assert.isNull(results[1].Reason__c);
        Assert.areEqual(unreleasedClaim.Id, results[2].Id);
        Assert.areEqual(unlinkedClaim.Id, results[3].Id);
        Assert.isTrue(HOT_SPServiceResourceController.getServiceResourceWageClaims(null).isEmpty());
    }

    @IsTest
    static void returnsInterestDetailsOnlyForReleasedAppointments() {
        ServiceResource resource = [SELECT Id FROM ServiceResource LIMIT 1];
        WorkOrderLineItem lineItem = createLineItem('Service resource interests');

        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentStatusHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentAccessHandler.class);
        myTriggers.disable(HOT_InterestedResourceHandler.class);
        ServiceAppointment appointment = createAppointment(lineItem, resource.Id, 'Completed', true);
        ServiceAppointment unreleased = createAppointment(lineItem, resource.Id, 'Completed', false);
        insert new List<ServiceAppointment>{ appointment, unreleased };

        HOT_InterestedResource__c interest = HOT_TestDataFactory.createInterestedResource(appointment.Id, resource.Id);
        interest.Comments__c = 'Testkommentar';
        insert new List<HOT_InterestedResource__c>{
            interest,
            HOT_TestDataFactory.createInterestedResource(unreleased.Id, resource.Id)
        };

        List<HOT_InterestedResource__c> results = HOT_SPServiceResourceController.getServiceResourceInterests(
            resource.Id
        );
        Assert.areEqual(1, results.size());
        Assert.areEqual(interest.Id, results[0].Id);
        Assert.areEqual(appointment.Id, results[0].ServiceAppointment__c);
        Assert.isNotNull(results[0].Name);
        ServiceAppointment savedAppointment = [
            SELECT AppointmentNumber
            FROM ServiceAppointment
            WHERE Id = :appointment.Id
        ];
        Assert.areEqual(savedAppointment.AppointmentNumber, results[0].AppointmentNumber__c);
        Assert.areEqual('Testkommentar', results[0].Comments__c);
        Assert.isTrue(HOT_SPServiceResourceController.getServiceResourceInterests(null).isEmpty());
    }

    @IsTest
    static void returnsHistoricalAssignmentsForReleasedAppointmentsRegardlessOfStatus() {
        ServiceResource resource = [SELECT Id FROM ServiceResource LIMIT 1];
        WorkOrderLineItem lineItem = createLineItem('Historical assignments');

        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentStatusHandler.class);
        myTriggers.disable(HOT_ServiceAppointmentAccessHandler.class);
        ServiceAppointment appointment = createAppointment(lineItem, resource.Id, 'Completed', true);
        appointment.EarliestStartTime = Datetime.newInstance(Date.today().addDays(1), Time.newInstance(9, 0, 0, 0));
        appointment.DueDate = appointment.EarliestStartTime.addHours(2);
        appointment.SchedStartTime = appointment.EarliestStartTime;
        appointment.SchedEndTime = appointment.DueDate;
        ServiceAppointment unreleased = createAppointment(lineItem, resource.Id, 'Completed', false);
        insert new List<ServiceAppointment>{ appointment, unreleased };

        HOT_HistoricallyAssignedResource__c canceled = new HOT_HistoricallyAssignedResource__c(
            ServiceResource__c = resource.Id,
            ServiceAppointment__c = appointment.Id,
            Status__c = 'Avlyst av bruker',
            StatusComment__c = 'Testkommentar'
        );
        HOT_HistoricallyAssignedResource__c removed = new HOT_HistoricallyAssignedResource__c(
            ServiceResource__c = resource.Id,
            ServiceAppointment__c = appointment.Id,
            Status__c = 'Tolk tatt av oppdraget'
        );
        HOT_HistoricallyAssignedResource__c unreleasedAssignment = new HOT_HistoricallyAssignedResource__c(
            ServiceResource__c = resource.Id,
            ServiceAppointment__c = unreleased.Id,
            Status__c = 'Avlyst av bruker'
        );
        insert new List<HOT_HistoricallyAssignedResource__c>{ canceled, removed, unreleasedAssignment };

        List<HOT_HistoricallyAssignedResource__c> results = HOT_SPServiceResourceController.getServiceResourceHistoricalAssignments(
            resource.Id
        );
        Map<Id, HOT_HistoricallyAssignedResource__c> resultsById = new Map<Id, HOT_HistoricallyAssignedResource__c>(
            results
        );
        Assert.areEqual(new Set<Id>{ canceled.Id, removed.Id }, resultsById.keySet());
        HOT_HistoricallyAssignedResource__c canceledResult = resultsById.get(canceled.Id);
        Assert.areEqual(appointment.Id, canceledResult.ServiceAppointment__c);
        Assert.isNotNull(canceledResult.ServiceAppointment__r.AppointmentNumber);
        Assert.areEqual(appointment.SchedStartTime, canceledResult.SchedStartTime__c);
        Assert.areEqual(appointment.SchedEndTime, canceledResult.SchedEndTime__c);
        Assert.areEqual('Testkommentar', canceledResult.StatusComment__c);
        Assert.isTrue(HOT_SPServiceResourceController.getServiceResourceHistoricalAssignments(null).isEmpty());
    }

    @IsTest
    static void returnsResourceAbsencesWithLatestStartFirst() {
        ServiceResource resource = [SELECT Id FROM ServiceResource LIMIT 1];
        Datetime startTime = Datetime.newInstance(Date.today().addDays(1), Time.newInstance(9, 0, 0, 0));
        ResourceAbsence older = new ResourceAbsence(
            ResourceId = resource.Id,
            Start = startTime,
            End = startTime.addHours(2),
            Type = 'Ferie'
        );
        ResourceAbsence newer = new ResourceAbsence(
            ResourceId = resource.Id,
            Start = startTime.addDays(1),
            End = startTime.addDays(1).addHours(2),
            Type = 'Ferie'
        );
        insert new List<ResourceAbsence>{ older, newer };

        List<ResourceAbsence> results = HOT_SPServiceResourceController.getServiceResourceAbsences(resource.Id);
        Assert.areEqual(2, results.size());
        Assert.areEqual(newer.Id, results[0].Id);
        Assert.isNotNull(results[0].AbsenceNumber);
        Assert.areEqual(newer.Start, results[0].Start);
        Assert.areEqual(newer.End, results[0].End);
        Assert.isNotNull(results[0].Type);
        Assert.areEqual(older.Id, results[1].Id);
        Assert.isTrue(HOT_SPServiceResourceController.getServiceResourceAbsences(null).isEmpty());
    }

    private static WorkOrderLineItem createLineItem(String name) {
        WorkType workType = HOT_TestDataFactory.createWorkType(name);
        insert workType;
        HOT_Request__c request = HOT_TestDataFactory.createRequest(name, workType);
        insert request;
        WorkOrder workOrder = HOT_TestDataFactory.createWorkOrder(request, workType);
        insert workOrder;
        WorkOrderLineItem lineItem = HOT_TestDataFactory.createWorkOrderLineItem(workOrder, workType);
        insert lineItem;
        return lineItem;
    }

    private static ServiceAppointment createAppointment(
        WorkOrderLineItem lineItem,
        Id resourceId,
        String status,
        Boolean released
    ) {
        ServiceAppointment appointment = HOT_TestDataFactory.createServiceAppointment(lineItem);
        appointment.Status = status;
        appointment.HOT_ServiceResource__c = resourceId;
        appointment.HOT_IsReleasedToTjenesteleverandor__c = released;
        return appointment;
    }
}
