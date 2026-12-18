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
