@IsTest
private class HOT_TjenesteleverandorFlowTest {
    @TestSetup
    static void configureStatusTransitions() {
        Type stubType = Type.forName('FSL_TestStub');
        if (stubType != null) {
            Callable stub = (Callable) stubType.newInstance();
            stub.call(
                'addStatusTransition',
                new Map<String, Object>{ 'fromStatus' => 'None', 'toStatus' => 'Released to Freelance' }
            );
            stub.call(
                'addStatusTransition',
                new Map<String, Object>{ 'fromStatus' => 'Released to Freelance', 'toStatus' => 'None' }
            );
        }
    }

    @IsTest
    static void transferredSetsTransferDateAndDeadline() {
        ServiceAppointment serviceAppointment = createServiceAppointment();
        insert serviceAppointment;
        serviceAppointment.HOT_IsReleasedToTjenesteleverandor__c = true;

        Test.startTest();
        update serviceAppointment;
        Test.stopTest();

        ServiceAppointment actual = getServiceAppointment(serviceAppointment.Id);
        System.assertEquals('Transferred', actual.HOT_TjenesteleverandorStatus__c);
        System.assertNotEquals(null, actual.HOT_TjenesteleverandorTransferDate__c);
        System.assertNotEquals(null, actual.HOT_TjenesteleverandorDeadline__c);
        System.assert(actual.HOT_TjenesteleverandorDeadline__c > actual.HOT_TjenesteleverandorTransferDate__c);
    }

    @IsTest
    static void acceptedSetsAcceptanceDateAndPreservesDeadline() {
        ServiceAppointment serviceAppointment = createServiceAppointment();
        insert serviceAppointment;
        serviceAppointment.HOT_IsReleasedToTjenesteleverandor__c = true;
        update serviceAppointment;

        Datetime deadline = getServiceAppointment(serviceAppointment.Id).HOT_TjenesteleverandorDeadline__c;
        System.assertNotEquals(null, deadline);

        Test.startTest();
        update new ServiceAppointment(Id = serviceAppointment.Id, HOT_TjenesteleverandorStatus__c = 'Accepted');
        Test.stopTest();

        ServiceAppointment actual = getServiceAppointment(serviceAppointment.Id);
        System.assertNotEquals(null, actual.HOT_TjenesteleverandorAcceptDate__c);
        System.assertEquals(deadline, actual.HOT_TjenesteleverandorDeadline__c);
        System.assertEquals('Accepted', actual.HOT_TjenesteleverandorStatus__c);
    }

    private static ServiceAppointment getServiceAppointment(Id serviceAppointmentId) {
        return [
            SELECT
                Status,
                HOT_IsReleasedToFreelance__c,
                HOT_IsReleasedToTjenesteleverandor__c,
                HOT_TjenesteleverandorStatus__c,
                HOT_TjenesteleverandorTransferDate__c,
                HOT_TjenesteleverandorAcceptDate__c,
                HOT_TjenesteleverandorDeadline__c
            FROM ServiceAppointment
            WHERE Id = :serviceAppointmentId
        ];
    }

    private static Group createOwnerQueueAndFormidlerGroup(String region) {
        Group formidlerGroup = new Group(
            Name = 'HOT group ' + region + ' formidler',
            DeveloperName = 'HOT_group_' + region + '_formidler',
            Type = 'Regular'
        );
        Group queue = new Group(Name = 'Queue ' + region, DeveloperName = 'queue_' + region, Type = 'Queue');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new List<Group>{ formidlerGroup, queue };
            insert new QueueSobject(QueueID = queue.Id, SobjectType = 'ServiceAppointment');
        }
        return queue;
    }

    private static ServiceAppointment createServiceAppointment() {
        return createServiceAppointments(1)[0];
    }

    private static List<ServiceAppointment> createServiceAppointments(Integer count) {
        WorkType workType = HOT_TestDataFactory.createWorkType();
        insert workType;
        HOT_Request__c request = HOT_TestDataFactory.createRequest('supplier flow', workType);
        insert request;
        WorkOrder workOrder = HOT_TestDataFactory.createWorkOrder(request, workType);
        insert workOrder;
        WorkOrderLineItem workOrderLineItem = HOT_TestDataFactory.createWorkOrderLineItem(workOrder, workType);
        insert workOrderLineItem;

        List<ServiceAppointment> serviceAppointments = new List<ServiceAppointment>();
        for (Integer index = 0; index < count; index++) {
            serviceAppointments.add(HOT_TestDataFactory.createServiceAppointment(workOrderLineItem));
        }
        return serviceAppointments;
    }
}
