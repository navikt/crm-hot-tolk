@IsTest
private class HOT_ServiceAppointmentNotificationTest {
    private static final String NAV_DISPATCHER_PROFILE = 'HOT Tolk Formidler';
    // 09.00–11.00 norsk tid
    private static final Datetime ORDERED_START = Datetime.newInstanceGmt(2036, 3, 12, 8, 0, 0);
    private static final Datetime ORDERED_END = Datetime.newInstanceGmt(2036, 3, 12, 10, 0, 0);

    @testSetup
    static void setup() {
        OperatingHours operatingHours = HOT_TestDataFactory.createOperatingHours();
        insert operatingHours;
        ServiceTerritory serviceTerritory = HOT_TestDataFactory.createServiceTerritory(operatingHours);
        insert serviceTerritory;

        Profile profile = [SELECT Id FROM Profile WHERE Name = 'Standard User' OR Name = 'Standardbruker' LIMIT 1];
        User user = HOT_TestDataFactory.createUser('user', profile);
        User user2 = HOT_TestDataFactory.createUser('user2', profile);
        insert new List<User>{ user, user2 };
        ServiceResource serviceResource = HOT_TestDataFactory.createServiceResource(user.Id);
        serviceResource.HOT_IsEmployedInterpreter__c = false;
        serviceResource.HOT_MobilePhoneOverride__c = '12345678';
        serviceResource.HOT_IsFreelanceInterpreter__c = true;

        ServiceResource serviceResource2 = HOT_TestDataFactory.createServiceResource(user2.Id);
        serviceResource2.HOT_IsEmployedInterpreter__c = true;
        insert new List<ServiceResource>{ serviceResource, serviceResource2 };

        ServiceTerritoryMember serviceTerritoryMember = HOT_TestDataFactory.createServiceTerritoryMember(
            serviceResource,
            serviceTerritory
        );
        ServiceTerritoryMember serviceTerritoryMember2 = HOT_TestDataFactory.createServiceTerritoryMember(
            serviceResource2,
            serviceTerritory
        );
        insert new List<ServiceTerritoryMember>{ serviceTerritoryMember, serviceTerritoryMember2 };

        HOT_Resource__c resource = new HOT_Resource__c();
        resource.Name = 'Test1';
        resource.Service_Resource__c = serviceResource.Id;
        HOT_Resource__c resource2 = new HOT_Resource__c();
        resource2.Name = 'Test2';
        resource2.Service_Resource__c = serviceResource2.Id;
        insert new List<HOT_Resource__c>{ resource, resource2 };

        HOT_ResourceMember__c resourceMember = new HOT_ResourceMember__c();
        resourceMember.Resource__c = resource.Id;
        resourceMember.Service_Resource__c = serviceResource.Id;
        HOT_ResourceMember__c resourceMember2 = new HOT_ResourceMember__c();
        resourceMember2.Resource__c = resource2.Id;
        resourceMember2.Service_Resource__c = serviceResource2.Id;
        insert new List<HOT_ResourceMember__c>{ resourceMember, resourceMember2 };

        WorkType workType = HOT_TestDataFactory.createWorkType();
        insert WorkType;
        Account acc = HOT_TestDataFactory.createAccount(true);
        insert acc;
        HOT_Request__c request = HOT_TestDataFactory.createRequest('subject', workType);
        request.PreferredResource1__c = resource.Id;
        request.Orderer__c = acc.Id;
        request.NumberOfInterpreters__c = 3;
        insert request;

        request.Status__c = 'Godkjent';
        update request;
    }

    @IsTest
    private static void expiredServiceProviderAcceptTimeEmptyListTest() {
        Test.startTest();
        HOT_ServiceAppointmentNotification.notifyDispatcherOnExpiredServiceProviderAcceptTime(
            new List<ServiceAppointment>()
        );
        Integer queries = Limits.getQueries();
        Integer dmlStatements = Limits.getDmlStatements();
        Test.stopTest();

        System.assertEquals(0, queries, 'Empty input must not query notification types or dispatcher groups');
        System.assertEquals(0, dmlStatements, 'Empty input must not perform DML');
    }

    @IsTest
    private static void expiredServiceProviderAcceptTimeSingleAppointmentTest() {
        verifyExpiredServiceProviderAcceptTimeNotifications(1, false);
    }

    @IsTest
    private static void expiredServiceProviderAcceptTimeMultipleQueuesTest() {
        verifyExpiredServiceProviderAcceptTimeNotifications(3, true);
    }

    private static void verifyExpiredServiceProviderAcceptTimeNotifications(
        Integer appointmentCount,
        Boolean includeMissingStartTime
    ) {
        List<Group> dispatcherGroups = new List<Group>{
            new Group(Name = 'Expiry dispatcher one', DeveloperName = 'HOT_group_999021_formidler', Type = 'Regular'),
            new Group(Name = 'Expiry dispatcher two', DeveloperName = 'HOT_group_999022_formidler', Type = 'Regular')
        };
        List<Group> queues = new List<Group>{
            new Group(Name = 'Expiry queue one', DeveloperName = 'queue_999021', Type = 'Queue'),
            new Group(Name = 'Expiry queue two', DeveloperName = 'queue_999022', Type = 'Queue')
        };
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert dispatcherGroups;
            insert queues;
            insert new List<GroupMember>{
                new GroupMember(GroupId = dispatcherGroups[0].Id, UserOrGroupId = UserInfo.getUserId()),
                new GroupMember(GroupId = dispatcherGroups[1].Id, UserOrGroupId = UserInfo.getUserId())
            };
        }

        List<ServiceAppointment> appointments = [
            SELECT Id, OwnerId, AppointmentNumber, Subject, EarliestStartTime
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            ORDER BY Id
            LIMIT :appointmentCount
        ];
        System.assertEquals(appointmentCount, appointments.size(), 'The test requires the requested appointments');
        for (Integer index = 0; index < appointments.size(); index++) {
            appointments[index].OwnerId = queues[Math.mod(index, queues.size())].Id;
        }
        if (includeMissingStartTime) {
            appointments[0].EarliestStartTime = null;
        }
        Integer notificationCountBefore = [SELECT COUNT() FROM HOT_Notification__c];

        Test.startTest();
        HOT_ServiceAppointmentNotification.notifyDispatcherOnExpiredServiceProviderAcceptTime(appointments);
        Integer queries = Limits.getQueries();
        Test.stopTest();

        System.assertEquals(3, queries, 'Dispatcher groups and notification type must be queried once per batch');
        System.assertEquals(
            notificationCountBefore,
            [SELECT COUNT() FROM HOT_Notification__c],
            'Dispatcher custom notifications must not create interpreter or service provider notification records'
        );
    }

    @IsTest
    private static void resourceCanceledNotifiesTLDispatcherTest() {
        verifyNotificationRecipients(true, false, false);
    }

    @IsTest
    private static void resourceCanceledNotifiesProviderGroupTest() {
        verifyNotificationRecipients(true, true, false);
    }

    @IsTest
    private static void canceledByUserNotifiesTLDispatcherTest() {
        verifyNotificationRecipients(false, false, false);
    }

    @IsTest
    private static void canceledByUserNotifiesProviderGroupTest() {
        verifyNotificationRecipients(false, true, false);
    }

    @IsTest
    private static void resourceCanceledDispatcherCreatesNoRecordsTest() {
        verifyNotificationRecipients(true, false, true);
    }

    @IsTest
    private static void canceledByUserDispatcherCreatesNoRecordsTest() {
        verifyNotificationRecipients(false, false, true);
    }

    private static void verifyNotificationRecipients(
        Boolean resourceCanceled,
        Boolean useGroup,
        Boolean isEmployedInterpreter
    ) {
        List<ServiceResource> resources = [
            SELECT Id, Name, RelatedRecordId
            FROM ServiceResource
            WHERE RelatedRecordId != NULL
            ORDER BY Name
        ];
        Set<Id> expectedRecipients = new Set<Id>{ resources[0].RelatedRecordId };
        if (useGroup) {
            expectedRecipients.add(resources[1].RelatedRecordId);
            System.runAs(new User(Id = UserInfo.getUserId())) {
                Group providerGroup = [
                    SELECT Id
                    FROM Group
                    WHERE DeveloperName = 'HOT_Tolk_Tjenesteleverandor' AND Type = 'Regular'
                ];
                delete [SELECT Id FROM GroupMember WHERE GroupId = :providerGroup.Id];
                insert new List<GroupMember>{
                    new GroupMember(GroupId = providerGroup.Id, UserOrGroupId = resources[0].RelatedRecordId),
                    new GroupMember(GroupId = providerGroup.Id, UserOrGroupId = resources[1].RelatedRecordId)
                };
            }
        }
        ServiceAppointment appointment = [
            SELECT
                Id,
                OwnerId,
                AppointmentNumber,
                Subject,
                EarliestStartTime,
                Status,
                HOT_WorkOrderLineItem__c,
                HOT_IsEmployedInterpreter__c,
                HOT_ServiceResource__c,
                HOT_CanceledByInterpreter__c,
                HOT_TLDispatcher__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        appointment.HOT_IsEmployedInterpreter__c = isEmployedInterpreter;
        appointment.HOT_ServiceResource__c = resources[0].Id;
        ServiceAppointment oldAppointment = appointment.clone(true, false, false, false);
        oldAppointment.HOT_ServiceResource__c = resources[0].Id;
        oldAppointment.HOT_CanceledByInterpreter__c = false;
        oldAppointment.Status = 'Dispatched';
        appointment.HOT_TLDispatcher__c = useGroup ? null : resources[0].RelatedRecordId;
        appointment.HOT_CanceledByInterpreter__c = resourceCanceled;
        appointment.Status = resourceCanceled ? 'Dispatched' : 'Canceled';
        Integer notificationCountBefore = [SELECT COUNT() FROM HOT_Notification__c];

        Test.startTest();
        HOT_ServiceAppointmentNotification.dispatcherServiceAppointmentChanged(
            new List<ServiceAppointment>{ appointment },
            new Map<Id, ServiceAppointment>{ appointment.Id => oldAppointment }
        );
        Test.stopTest();

        if (isEmployedInterpreter) {
            System.assertEquals(
                notificationCountBefore,
                [SELECT COUNT() FROM HOT_Notification__c],
                'Dispatcher notifications must not create HOT_Notification__c records'
            );
            return;
        }

        List<HOT_Notification__c> notifications = [
            SELECT Tjenesteleverandor__c, HOT_Subject__c, HOT_NotificationText__c, HOT_RelatedObjectType__c
            FROM HOT_Notification__c
            WHERE HOT_RelatedObject__c = :appointment.Id AND Tjenesteleverandor__c != NULL
        ];
        System.assertEquals(expectedRecipients.size(), notifications.size());
        Set<Id> actualRecipients = new Set<Id>();
        for (HOT_Notification__c notification : notifications) {
            actualRecipients.add(notification.Tjenesteleverandor__c);
            System.assertEquals('serviceAppointment', notification.HOT_RelatedObjectType__c);
            System.assertEquals(
                resourceCanceled
                    ? 'Tolk tar seg av: \n' + appointment.AppointmentNumber
                    : appointment.AppointmentNumber +
                      ' - ' +
                      appointment.EarliestStartTime?.format('d.M.yyyy') +
                      ' -  Avlyst',
                notification.HOT_Subject__c
            );
            System.assert(
                notification.HOT_NotificationText__c.contains(
                    resourceCanceled ? resources[0].Name + ' meldte seg av' : 'er avlyst.'
                )
            );
        }
        System.assertEquals(expectedRecipients, actualRecipients);
    }

    @IsTest
    private static void notifyResourceAndDispatcherTest() {
        List<ServiceResource> testResources = [
            SELECT Id, HOT_IsEmployedInterpreter__c
            FROM ServiceResource
            WHERE HOT_IsEmployedInterpreter__c = TRUE
        ];

        //AR på SA
        ServiceAppointment serviceAppointment = [
            SELECT Id, HOT_ServiceResource__c, HOT_AssignedResourceId__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];

        Test.startTest();

        AssignedResource assignedResource = HOT_TestDataFactory.createAssignedResource(
            serviceAppointment.Id,
            testResources[0].Id
        );

        insert assignedResource;
        serviceAppointment.Status = 'Dispatched';
        update serviceAppointment;

        serviceAppointment = [
            SELECT Id, HOT_ServiceResource__c, Status, HOT_AssignedResourceId__c
            FROM ServiceAppointment
            WHERE Id = :serviceAppointment.Id
            LIMIT 1
        ];

        system.assertEquals('Dispatched', serviceAppointment.Status, 'Could not set status');

        //Bytte av AR
        serviceAppointment = [
            SELECT Id, HOT_ServiceResource__c, HOT_AssignedResourceId__c
            FROM ServiceAppointment
            WHERE Id = :serviceAppointment.Id
            LIMIT 1
        ];

        if (testResources.size() > 1) {
            assignedResource = HOT_TestDataFactory.createAssignedResource(serviceAppointment.Id, testResources[1].Id);
            insert assignedResource;
            serviceAppointment.HOT_AssignedResourceId__c = assignedResource.Id;
            update serviceAppointment;
        }

        serviceAppointment = [
            SELECT Id, HOT_ServiceResource__c, HOT_AssignedResourceId__c
            FROM ServiceAppointment
            WHERE Id = :serviceAppointment.Id
            LIMIT 1
        ];

        //Tolk tar seg av
        serviceAppointment.HOT_IsNotifyDispatcher__c = true;
        serviceAppointment.HOT_CanceledByInterpreter__c = true;
        update serviceAppointment;

        serviceAppointment = [
            SELECT Id, HOT_CanceledByInterpreter__c, HOT_IsNotifyDispatcher__c
            FROM ServiceAppointment
            WHERE Id = :serviceAppointment.Id
            LIMIT 1
        ];

        system.assertEquals(
            true,
            serviceAppointment.HOT_CanceledByInterpreter__c,
            'Could not set HOT_CanceledByInterpreter__c'
        );

        //endring av skjermtolk/oppmøtetolk
        serviceAppointment.HOT_IsNotifyDispatcher__c = true;
        serviceAppointment.Status = 'Dispatched';
        serviceAppointment.HOT_IsScreenInterpreterNew__c = true;
        serviceAppointment.PostalCode = '3044';
        update serviceAppointment;

        //Avlyst på vegne av bruker
        serviceAppointment.HOT_IsNotifyDispatcher__c = true;
        serviceAppointment.Status = 'Canceled';
        update serviceAppointment;

        Test.stopTest();

        serviceAppointment = [SELECT Id, Status FROM ServiceAppointment WHERE Id = :serviceAppointment.Id LIMIT 1];

        system.assertEquals('Canceled', serviceAppointment.Status, 'Could not set Status');
    }

    @IsTest
    private static void canceledByUserTest() {
        ServiceAppointment sa = [
            SELECT Id, AppointmentNumber, EarliestStartTime
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        ServiceResource serviceResource = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];

        AssignedResource ar = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert ar;
        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        Test.startTest();

        sa.Status = 'Canceled';

        update sa;

        Test.stopTest();
        List<HOT_Notification__c> notifications = [SELECT Id, HOT_NotificationText__c FROM HOT_Notification__c];
        System.assertEquals(1, notifications.size(), 'There should be one notification record after status change');
    }

    @IsTest
    private static void canceledByUserSMSTest() {
        HOT_Request__c request = [SELECT Id FROM HOT_Request__c WHERE PreferredResource1__r.Name = 'Test1' LIMIT 1];
        ServiceResource serviceResource = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];
        myTriggers.disable(HOT_ServiceResourceHandler.class);
        serviceResource.HOT_NotificationChannel__c = 'SMS';
        update serviceResource;
        ServiceAppointment sa = [SELECT Id FROM ServiceAppointment WHERE HOT_Request__c = :request.Id LIMIT 1];

        AssignedResource ar = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert ar;
        System.assertEquals(0, [SELECT COUNT() FROM SMS__c], 'There should be no SMS records before test starts');
        Test.startTest();
        sa.Status = 'Canceled';
        update sa;
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM SMS__c], 'TThere should be one SMS record after test');
    }

    @IsTest
    private static void timeChangedTest() {
        ServiceAppointment sa = [
            SELECT Id, HOT_ServiceResource__r.HOT_NotificationChannel__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        DateTime now = DateTime.now();
        DateTime newTime = now.addDays(2);
        DateTime newTime2 = newTime.addHours(2);
        sa.EarliestStartTime = newTime;
        sa.DueDate = newTime2;
        update sa;
        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        System.assertEquals(0, [SELECT COUNT() FROM SMS__c], 'There should be no SMS records before test starts');

        ServiceResource serviceResource = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];

        AssignedResource assignedResource = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert assignedResource;

        Test.startTest();

        now = DateTime.now();
        newTime = now.addDays(3);
        newTime2 = newTime.addHours(3);
        sa.EarliestStartTime = newTime;
        sa.DueDate = newTime2;
        update sa;
        Test.stopTest();
        System.assertEquals(
            1,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be one notification record after time change'
        );
        System.assertEquals(0, [SELECT COUNT() FROM SMS__c], 'There should be no SMS records after time change');
    }
    @IsTest
    private static void timeChangedSMSTest() {
        ServiceAppointment sa = [
            SELECT Id, HOT_ServiceResource__r.HOT_NotificationChannel__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        DateTime now = DateTime.now();
        DateTime newTime = now.addDays(2);
        DateTime newTime2 = newTime.addHours(2);
        sa.EarliestStartTime = newTime;
        sa.DueDate = newTime2;
        update sa;

        ServiceResource serviceResource = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];
        myTriggers.disable(HOT_ServiceResourceHandler.class);
        serviceResource.HOT_NotificationChannel__c = 'SMS';
        update serviceResource;
        AssignedResource assignedResource = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert assignedResource;

        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        System.assertEquals(0, [SELECT COUNT() FROM SMS__c], 'There should be no SMS records before test starts');

        Test.startTest();

        now = DateTime.now();
        newTime = now.addDays(3);
        newTime2 = newTime.addHours(3);
        sa.EarliestStartTime = newTime;
        sa.DueDate = newTime2;
        update sa;

        Test.stopTest();

        System.assertEquals(
            1,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be one notification record after time change'
        );
        System.assertEquals(1, [SELECT COUNT() FROM SMS__c], 'There should be one SMS records after time change');
    }

    @IsTest
    private static void addressChangedTest() {
        ServiceAppointment sa = [
            SELECT Id, HOT_ServiceResource__r.HOT_NotificationChannel__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        sa.Status = 'Dispatched';
        update sa;

        ServiceResource serviceResource = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];

        AssignedResource assignedResource = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert assignedResource;

        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        System.assertEquals(0, [SELECT COUNT() FROM SMS__c], 'There should be no SMS records before test starts');

        Test.startTest();

        sa.Street = 'Tolkeveien 123';
        update sa;
        Test.stopTest();
        List<HOT_Notification__c> notifications = [SELECT Id, HOT_NotificationText__c FROM HOT_Notification__c];
        System.assertEquals(1, notifications.size(), 'There should be one notification record after time change');
        System.assert(
            notifications[0].HOT_NotificationText__c.startsWith('Ny adresse er'),
            'Notification text is incorrect'
        );
        System.assertEquals(0, [SELECT COUNT() FROM SMS__c], 'There should be no SMS records after time change');
    }

    @IsTest
    private static void addressChangedSMSTest() {
        ServiceAppointment sa = [
            SELECT Id, HOT_ServiceResource__r.HOT_NotificationChannel__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        sa.Status = 'Dispatched';
        update sa;

        ServiceResource serviceResource = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];
        myTriggers.disable(HOT_ServiceResourceHandler.class);
        serviceResource.HOT_NotificationChannel__c = 'SMS';
        update serviceResource;
        AssignedResource assignedResource = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert assignedResource;

        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        System.assertEquals(0, [SELECT COUNT() FROM SMS__c], 'There should be no SMS records before test starts');

        Test.startTest();

        sa.Street = 'Tolkeveien 123';
        update sa;
        Test.stopTest();
        List<HOT_Notification__c> notifications = [SELECT Id, HOT_Subject__c FROM HOT_Notification__c];
        System.assertEquals(1, notifications.size(), 'There should be one notification record after address change');
        System.assert(notifications[0].HOT_Subject__c.contains('har endret adresse'), 'Notification text is incorrect');
        List<SMS__c> smss = [SELECT Id, Message__c FROM SMS__c];
        System.assertEquals(1, smss.size(), 'There should be no SMS records after address change');
        System.assert(smss[0].Message__c.contains('har endret adresse'), 'SMS text is incorrect');
    }

    @IsTest
    private static void notifyInterpretersOnChangedResourceTest() {
        ServiceAppointment sa = [
            SELECT
                Id,
                HOT_ServiceResource__r.HOT_NotificationChannel__c,
                HOT_AssignedResourceId__c,
                HOT_WorkOrderLineItem__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        ServiceResource freelanceResource = [
            SELECT Id, RelatedRecordId
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];
        ServiceResource employeeResource = [
            SELECT Id, RelatedRecordId
            FROM ServiceResource
            WHERE HOT_IsEmployedInterpreter__c = TRUE
            LIMIT 1
        ];

        HOT_Request__c request = [
            SELECT Id, Orderer__c
            FROM HOT_Request__c
            WHERE PreferredResource1__r.Name = 'Test1'
            LIMIT 1
        ];

        WorkOrderLineItem workOrderLineItem = [
            SELECT Id, WorkOrderId
            FROM WorkOrderLineItem
            WHERE Id = :sa.HOT_WorkOrderLineItem__c
            LIMIT 1
        ];

        ServiceAppointment sa2 = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
        sa2.HOT_Request__c = request.Id;
        sa2.Subject = 'Flertolksoppdrag med endring av medtolk';
        insert sa2;

        myTriggers.disable(HOT_ServiceAppointmentHandler.class);

        List<AssignedResource> assignedResources = new List<AssignedResource>();
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa.Id, freelanceResource.Id));
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa2.Id, employeeResource.Id));
        insert assignedResources;

        sa.Status = 'Dispatched';
        sa2.Status = 'Dispatched';

        update new List<ServiceAppointment>{ sa, sa2 };

        myTriggers.enable(HOT_ServiceAppointmentHandler.class);
        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        Test.startTest();

        sa.HOT_ServiceResource__c = employeeResource.Id;
        sa.HOT_AssignedResourceId__c = employeeResource.RelatedRecordId;

        update new List<ServiceAppointment>{ sa, sa2 };

        Test.stopTest();

        List<HOT_Notification__c> notifications = [
            SELECT Id, HOT_Subject__c, HOT_NotificationText__c
            FROM HOT_Notification__c
        ];
        System.assertEquals(2, notifications.size(), 'There should be 2 notification records after resource change');
        System.assert(
            notifications[0].HOT_Subject__c.startsWith('Du er tildelt oppdraget'),
            'Expected assing notification'
        );
        System.assert(notifications[1].HOT_Subject__c.startsWith('Endring av medtolk'), 'Expected change notification');
    }

    @IsTest
    private static void notifyInterpretersOnChangedResourceSMSTest() {
        ServiceAppointment sa = [
            SELECT
                Id,
                HOT_ServiceResource__r.HOT_NotificationChannel__c,
                HOT_AssignedResourceId__c,
                HOT_WorkOrderLineItem__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        ServiceResource freelanceResource = [
            SELECT Id, RelatedRecordId
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];
        ServiceResource employeeResource = [
            SELECT Id, RelatedRecordId
            FROM ServiceResource
            WHERE HOT_IsEmployedInterpreter__c = TRUE
            LIMIT 1
        ];
        Account acc = [SELECT Id FROM Account LIMIT 1];

        myTriggers.disable(HOT_ServiceResourceHandler.class);
        freelanceResource.HOT_NotificationChannel__c = 'SMS';
        freelanceResource.AccountId = acc.id;
        employeeResource.HOT_NotificationChannel__c = 'SMS';
        employeeResource.AccountId = acc.id;
        update new List<ServiceResource>{ freelanceResource, employeeResource };

        HOT_Request__c request = [
            SELECT Id, Orderer__c
            FROM HOT_Request__c
            WHERE PreferredResource1__r.Name = 'Test1'
            LIMIT 1
        ];

        WorkOrderLineItem workOrderLineItem = [
            SELECT Id, WorkOrderId
            FROM WorkOrderLineItem
            WHERE Id = :sa.HOT_WorkOrderLineItem__c
            LIMIT 1
        ];

        ServiceAppointment sa2 = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
        sa2.HOT_Request__c = request.Id;
        sa2.Subject = 'Flertolksoppdrag med endring av medtolk';
        insert sa2;

        myTriggers.disable(HOT_ServiceAppointmentHandler.class);

        List<AssignedResource> assignedResources = new List<AssignedResource>();
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa.Id, freelanceResource.Id));
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa2.Id, freelanceResource.Id));
        insert assignedResources;

        sa.Status = 'Dispatched';
        sa2.Status = 'Dispatched';

        update new List<ServiceAppointment>{ sa, sa2 };

        myTriggers.enable(HOT_ServiceAppointmentHandler.class);
        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        Test.startTest();

        sa2.HOT_ServiceResource__c = employeeResource.Id;
        sa2.HOT_AssignedResourceId__c = employeeResource.RelatedRecordId;

        update new List<ServiceAppointment>{ sa, sa2 };

        Test.stopTest();
        List<SMS__c> smss = [SELECT Id, Message__c FROM SMS__c];
        System.assertEquals(2, smss.size(), 'There should be 2 SMS records after resource change');
        System.assert(smss[0].Message__c.startsWith('INFO\nDu er tildelt oppdraget'), 'Expexting assing SMS');
        System.assert(
            smss[1].Message__c.startsWith('INFO\nMedtolk på et oppdrag du er tildelt er blitt endret'),
            'Expecting change cointerpreter SMS'
        );

        List<HOT_Notification__c> notifications = [
            SELECT Id, HOT_Subject__c, HOT_NotificationText__c
            FROM HOT_Notification__c
        ];
        System.assertEquals(2, notifications.size(), 'There should be 2 notification records after resource change');
        System.assert(
            notifications[0].HOT_Subject__c.startsWith('INFO\n Du er tildelt oppdraget '),
            'Expected assing notification'
        );
        System.assert(notifications[1].HOT_Subject__c.startsWith('Endring av medtolk'), 'Expected change notification');
    }

    @IsTest
    private static void testFormatTimePeriod() {
        Datetime startDate = Datetime.newInstance(2023, 10, 20, 9, 0, 0);
        Datetime endDate = Datetime.newInstance(2023, 10, 20, 15, 30, 0);

        String result = HOT_ServiceAppointmentNotification.formatTimePeriod(startDate, endDate);

        String expected = '20.10.2023\nKlokkeslett: 09.00 - 15.30';

        System.assertEquals(expected, result, 'The formatted time period is incorrect.');
    }

    @IsTest
    private static void notifyInterpretersOnCoInterpreterRemovedTest() {
        ServiceResource serviceResource = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsEmployedInterpreter__c = TRUE
            LIMIT 1
        ];
        ServiceResource serviceResourceFreelance = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];
        ServiceAppointment sa = [
            SELECT
                Id,
                HOT_WorkOrderLineItem__c,
                DueDate,
                AccountId,
                SchedEndTime,
                SchedStartTime,
                AppointmentNumber,
                EarliestStartTime,
                HOT_AddressFormated__c,
                HOT_Request__r.Orderer__c,
                HOT_AssignedResourceId__c,
                HOT_ServiceResource__r.Name,
                HOT_IsEmployedInterpreter__c,
                HOT_ServiceResource__r.AccountId,
                HOT_WorkOrderLineItem__r.WorkOrderId,
                HOT_ServiceResource__r.HOT_NotificationChannel__c,
                HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        HOT_Request__c request = [
            SELECT Id, Orderer__c
            FROM HOT_Request__c
            WHERE PreferredResource1__r.Name = 'Test1'
            LIMIT 1
        ];

        WorkOrderLineItem workOrderLineItem = [
            SELECT Id, WorkOrderId
            FROM WorkOrderLineItem
            WHERE Id = :sa.HOT_WorkOrderLineItem__c
            LIMIT 1
        ];

        ServiceAppointment sa2 = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
        sa2.HOT_Request__c = request.Id;
        sa2.Subject = 'Flertolksoppdrag med endring av medtolk';
        insert sa2;
        myTriggers.disable(HOT_ServiceAppointmentHandler.class);

        List<AssignedResource> assignedResources = new List<AssignedResource>();
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id));
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa2.Id, serviceResourceFreelance.Id));
        insert assignedResources;

        sa.Status = 'Dispatched';
        sa2.Status = 'Dispatched';

        update new List<ServiceAppointment>{ sa, sa2 };
        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        myTriggers.enable(HOT_ServiceAppointmentHandler.class);

        Test.startTest();

        delete assignedResources[0];

        Test.stopTest();

        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records after cointerpreter removed'
        );
    }
    @IsTest
    private static void notifyInterpretersOnCoInterpreterChangedTest() {
        Profile profile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User user = HOT_TestDataFactory.createUser('admin', profile);
        insert user;
        ServiceResource serviceResourceNew = HOT_TestDataFactory.createServiceResource(user.Id);
        serviceResourceNew.HOT_IsEmployedInterpreter__c = false;
        serviceResourceNew.HOT_IsFreelanceInterpreter__c = true;
        serviceResourceNew.Name = 'Test2';
        insert serviceResourceNew;

        ServiceResource serviceResource = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsEmployedInterpreter__c = TRUE
            LIMIT 1
        ];
        ServiceResource serviceResourceFreelance = [
            SELECT Id
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];
        ServiceAppointment sa = [
            SELECT Id, HOT_WorkOrderLineItem__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        HOT_Request__c request = [
            SELECT Id, Orderer__c
            FROM HOT_Request__c
            WHERE PreferredResource1__r.Name = 'Test1'
            LIMIT 1
        ];

        WorkOrderLineItem workOrderLineItem = [
            SELECT Id, WorkOrderId
            FROM WorkOrderLineItem
            WHERE Id = :sa.HOT_WorkOrderLineItem__c
            LIMIT 1
        ];

        ServiceAppointment sa2 = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
        sa2.HOT_Request__c = request.Id;
        sa2.Subject = 'Flertolksoppdrag med endring av medtolk';
        insert sa2;
        myTriggers.disable(HOT_ServiceAppointmentHandler.class);

        List<AssignedResource> assignedResources = new List<AssignedResource>();
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id));
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa2.Id, serviceResourceFreelance.Id));
        insert assignedResources;

        sa.Status = 'Dispatched';
        sa2.Status = 'Dispatched';

        update new List<ServiceAppointment>{ sa, sa2 };

        myTriggers.enable(HOT_ServiceAppointmentHandler.class);

        Test.startTest();

        AssignedResource assignedResource = [
            SELECT Id
            FROM AssignedResource
            WHERE ServiceAppointmentId = :sa.Id
            LIMIT 1
        ];
        assignedResource.ServiceResourceId = serviceResourceNew.Id;
        update assignedResource;
        Test.stopTest();
        List<HOT_Notification__c> notifications = [SELECT Id, HOT_Subject__c FROM HOT_Notification__c];
        System.assertEquals(3, notifications.size(), 'There should be 2 notification records after resource change');
        System.assert(notifications[0].HOT_Subject__c.endsWith('Tatt av oppdraget'), 'Expected remove notification');
        System.assert(
            notifications[1].HOT_Subject__c.startsWith('Du er tildelt oppdraget '),
            'Expected assing notification'
        );
        System.assert(notifications[2].HOT_Subject__c.startsWith('Endring av medtolk'), 'Expected change notification');
    }
    @IsTest
    private static void getTargetPageRefInterpreterOnChangedTest() {
        Test.startTest();
        HOT_Request__c request = [SELECT Id FROM HOT_Request__c LIMIT 1];
        String result = HOT_ServiceAppointmentNotification.getTargetPageRefInterpreterOnChanged('my', request.Id);
        Test.stopTest();
        System.assertEquals(
            '{type: "comm__namedPage",attributes: {pageName: "mine-oppdrag"}, state: {list: "my", id: "' +
                request.Id +
                '"}}',
            result
        );
    }
    @IsTest
    private static void resourceChangedNullTest() {
        ServiceAppointment sa = [
            SELECT
                Id,
                HOT_ServiceResource__r.HOT_NotificationChannel__c,
                HOT_AssignedResourceId__c,
                HOT_WorkOrderLineItem__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        ServiceResource freelanceResource = [
            SELECT Id, RelatedRecordId
            FROM ServiceResource
            WHERE HOT_IsFreelanceInterpreter__c = TRUE
            LIMIT 1
        ];

        Account acc = [SELECT Id FROM Account LIMIT 1];

        myTriggers.disable(HOT_ServiceResourceHandler.class);
        freelanceResource.HOT_NotificationChannel__c = null;
        freelanceResource.AccountId = acc.id;
        update new List<ServiceResource>{ freelanceResource };
        myTriggers.enable(HOT_ServiceResourceHandler.class);

        myTriggers.disable(HOT_ServiceAppointmentHandler.class);

        List<AssignedResource> assignedResources = new List<AssignedResource>();
        assignedResources.add(HOT_TestDataFactory.createAssignedResource(sa.Id, freelanceResource.Id));
        insert assignedResources;

        sa.Status = 'Dispatched';

        update sa;

        myTriggers.enable(HOT_ServiceAppointmentHandler.class);
        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        Test.startTest();

        sa.HOT_ServiceResource__c = null;
        sa.HOT_AssignedResourceId__c = null;
        sa.HOT_CanceledByInterpreter__c = false;

        update sa;

        Test.stopTest();

        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be 0 notification records after resource remove'
        );
    }

    @isTest
    private static void notifyInterpretersOnNewFilesTest() {
        ServiceAppointment sa = [
            SELECT
                Id,
                HOT_ServiceResource__r.HOT_NotificationChannel__c,
                HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c,
                HOT_ServiceResource__r.RelatedRecordId,
                AppointmentNumber,
                HOT_IsEmployedInterpreter__c,
                HOT_ServiceResource__c,
                HOT_AssignedResourceId__c,
                HOT_WorkOrderLineItem__c
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            LIMIT 1
        ];
        ServiceResource serviceResource = [
            SELECT HOT_NotificationChannel__c, HOT_MobilePhoneOverride__c, HOT_IsEmployedInterpreter__c
            FROM ServiceResource
            WHERE HOT_IsEmployedInterpreter__c = FALSE
            LIMIT 1
        ];
        myTriggers.disable(HOT_ServiceResourceHandler.class);
        serviceResource.HOT_NotificationChannel__c = 'Push-varsel i appen';
        update serviceResource;

        AssignedResource assignedResource = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert assignedResource;

        myTriggers.disable(HOT_ServiceAppointmentHandler.class);
        sa.Status = 'Dispatched';

        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        Test.startTest();
        HOT_ServiceAppointmentNotification.notifyInterpretersOnNewFiles(new Set<Id>{ sa.Id });
        Test.stopTest();
        List<HOT_Notification__c> notifications = [SELECT Id, HOT_Subject__c FROM HOT_Notification__c];
        System.assertEquals(1, notifications.size(), 'There should be 1 notification record after new file ');
        System.assert(
            notifications[0].HOT_Subject__c.startsWith('Nytt vedlegg er lagt til'),
            'Expected new file notification'
        );
    }

    @IsTest
    private static void screenInterpreterChangedTest() {
        ServiceAppointment sa = [SELECT Id FROM ServiceAppointment WHERE Subject = 'subject' LIMIT 1];
        ServiceResource serviceResource = [
            SELECT HOT_NotificationChannel__c, HOT_MobilePhoneOverride__c, HOT_IsEmployedInterpreter__c
            FROM ServiceResource
            WHERE HOT_IsEmployedInterpreter__c = FALSE
            LIMIT 1
        ];
        myTriggers.disable(HOT_ServiceResourceHandler.class);
        serviceResource.HOT_NotificationChannel__c = 'Push-varsel i appen';
        update serviceResource;

        AssignedResource assignedResource = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert assignedResource;

        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        Test.startTest();
        sa.HOT_IsScreenInterpreterNew__c = true;
        update sa;
        Test.stopTest();
        List<HOT_Notification__c> notifications = [SELECT Id, HOT_Subject__c FROM HOT_Notification__c];
        System.assertEquals(
            1,
            notifications.size(),
            'There should be 1 notification record after interpreter type change'
        );
        System.assert(
            notifications[0].HOT_Subject__c.endsWith('endret til skjermtolk'),
            'Expected new interpreter type change notification'
        );
    }

    @IsTest
    private static void screenInterpreterChangedNullTest() {
        ServiceAppointment sa = [SELECT Id FROM ServiceAppointment WHERE Subject = 'subject' LIMIT 1];
        ServiceResource serviceResource = [
            SELECT HOT_NotificationChannel__c, HOT_MobilePhoneOverride__c, HOT_IsEmployedInterpreter__c
            FROM ServiceResource
            WHERE HOT_IsEmployedInterpreter__c = FALSE
            LIMIT 1
        ];
        myTriggers.disable(HOT_ServiceResourceHandler.class);
        serviceResource.HOT_NotificationChannel__c = null;
        update serviceResource;

        AssignedResource assignedResource = HOT_TestDataFactory.createAssignedResource(sa.Id, serviceResource.Id);
        insert assignedResource;

        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be no notification records before test starts'
        );
        Test.startTest();
        sa.HOT_IsScreenInterpreterNew__c = true;
        update sa;
        Test.stopTest();
        System.assertEquals(
            0,
            [SELECT COUNT() FROM HOT_Notification__c],
            'There should be 0 notification records after interpreter type change'
        );
    }

    @IsTest
    private static void navChangesPlannedTimeTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User navDispatcher = insertUserWithProfile('navform', NAV_DISPATCHER_PROFILE);
        ServiceAppointment sa = acceptServiceAppointments(recipient)[0];

        Test.startTest();
        System.runAs(navDispatcher) {
            update new ServiceAppointment(
                Id = sa.Id,
                SchedStartTime = ORDERED_START.addHours(1),
                SchedEndTime = ORDERED_END.addHours(1)
            );
        }
        Test.stopTest();

        assertNavChangeNotification(sa, recipient, 'Tidspunktet ble endret til 12.03.2036 10.00–12.00');
    }

    @IsTest
    private static void navChangesOrderedTimeAcrossMidnightTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User navDispatcher = insertUserWithProfile('navform', NAV_DISPATCHER_PROFILE);
        ServiceAppointment sa = acceptServiceAppointments(recipient)[0];

        Test.startTest();
        System.runAs(navDispatcher) {
            update new ServiceAppointment(
                Id = sa.Id,
                EarliestStartTime = ORDERED_START.addHours(14),
                DueDate = ORDERED_END.addHours(14)
            );
        }
        Test.stopTest();

        assertNavChangeNotification(sa, recipient, 'Tidspunktet ble endret til 12.03.2036 23.00 – 13.03.2036 01.00');
    }

    @IsTest
    private static void navChangesWorkTypeTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User navDispatcher = insertUserWithProfile('navform', NAV_DISPATCHER_PROFILE);
        ServiceAppointment sa = acceptServiceAppointments(recipient)[0];
        WorkType newWorkType = HOT_TestDataFactory.createWorkType('Ny tolkemetode');
        insert newWorkType;

        Test.startTest();
        System.runAs(navDispatcher) {
            update new ServiceAppointment(Id = sa.Id, WorkTypeId = newWorkType.Id);
        }
        Test.stopTest();

        assertNavChangeNotification(sa, recipient, 'Tolkemetode ble endret til Ny tolkemetode');
    }

    @IsTest
    private static void navChangesAddressInBulkTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User navDispatcher = insertUserWithProfile('navform', NAV_DISPATCHER_PROFILE);
        List<ServiceAppointment> serviceAppointments = acceptServiceAppointments(recipient);
        System.assertEquals(3, serviceAppointments.size(), 'Expected 3 service appointments from setup');

        serviceAppointments[0].Street = 'Nygata 2';
        serviceAppointments[1].Street = null;
        serviceAppointments[1].PostalCode = null;
        serviceAppointments[1].City = null;
        serviceAppointments[2].Street = 'a'.repeat(250);
        Test.startTest();
        System.runAs(navDispatcher) {
            update serviceAppointments;
        }
        Test.stopTest();

        assertNavChangeNotification(serviceAppointments[0], recipient, 'Adressen ble endret til Nygata 2, 0150 Oslo');
        assertNavChangeNotification(serviceAppointments[1], recipient, 'Adressen ble fjernet');
        String longText = 'Adressen ble endret til ' + 'a'.repeat(250);
        assertNavChangeNotification(serviceAppointments[2], recipient, longText.substring(0, 254) + '…');
    }

    @IsTest
    private static void navChangesSeveralFieldsTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User navDispatcher = insertUserWithProfile('navform', NAV_DISPATCHER_PROFILE);
        ServiceAppointment sa = acceptServiceAppointments(recipient)[0];
        WorkType newWorkType = HOT_TestDataFactory.createWorkType('Ny tolkemetode');
        insert newWorkType;

        Test.startTest();
        System.runAs(navDispatcher) {
            update new ServiceAppointment(
                Id = sa.Id,
                SchedStartTime = ORDERED_START.addHours(1),
                SchedEndTime = ORDERED_END.addHours(1),
                WorkTypeId = newWorkType.Id,
                Street = 'Nygata 2'
            );
        }
        Test.stopTest();

        assertNavChangeNotification(
            sa,
            recipient,
            'Tidspunktet ble endret til 12.03.2036 10.00–12.00\n' +
                'Tolkemetode ble endret til Ny tolkemetode\n' +
                'Adressen ble endret til Nygata 2, 0150 Oslo'
        );
    }

    @IsTest
    private static void navDerivedPlannedTimeChangeTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User navDispatcher = insertUserWithProfile('navform', NAV_DISPATCHER_PROFILE);
        List<ServiceAppointment> serviceAppointments = acceptServiceAppointments(recipient);
        ServiceAppointment actualTimeSa = serviceAppointments[0];
        ServiceAppointment statusNoneSa = serviceAppointments[1];
        update new ServiceAppointment(
            Id = statusNoneSa.Id,
            Status = 'Scheduled',
            SchedStartTime = ORDERED_START.addHours(1),
            SchedEndTime = ORDERED_END.addHours(1)
        );

        // Adressen endres samtidig for å vise at kun tidslinjen utelates
        Test.startTest();
        System.runAs(navDispatcher) {
            update new List<ServiceAppointment>{
                new ServiceAppointment(
                    Id = actualTimeSa.Id,
                    ActualStartTime = ORDERED_START.addHours(1),
                    ActualEndTime = ORDERED_END.addHours(1),
                    Street = 'Nygata 2'
                ),
                new ServiceAppointment(Id = statusNoneSa.Id, Status = 'None', Street = 'Nygata 2')
            };
        }
        Test.stopTest();

        Map<Id, ServiceAppointment> updatedById = new Map<Id, ServiceAppointment>(
            [SELECT SchedStartTime FROM ServiceAppointment WHERE Id IN :serviceAppointments]
        );
        System.assertEquals(
            ORDERED_START.addHours(1),
            updatedById.get(actualTimeSa.Id).SchedStartTime,
            'Actual time should overwrite planned time'
        );
        System.assertEquals(
            ORDERED_START,
            updatedById.get(statusNoneSa.Id).SchedStartTime,
            'Status None should reset planned time to ordered time'
        );
        assertNavChangeNotification(actualTimeSa, recipient, 'Adressen ble endret til Nygata 2, 0150 Oslo');
        assertNavChangeNotification(statusNoneSa, recipient, 'Adressen ble endret til Nygata 2, 0150 Oslo');
    }

    @IsTest
    private static void navChangesOutsideCriteriaTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User navDispatcher = insertUserWithProfile('navform', NAV_DISPATCHER_PROFILE);
        List<ServiceAppointment> serviceAppointments = acceptServiceAppointments(recipient);
        serviceAppointments[0].HOT_TjenesteleverandorStatus__c = 'Transferred';
        serviceAppointments[2].HOT_TLDispatcher__c = null;
        update serviceAppointments;

        Test.startTest();
        System.runAs(navDispatcher) {
            update new List<ServiceAppointment>{
                new ServiceAppointment(Id = serviceAppointments[0].Id, Street = 'Ikke akseptert'),
                new ServiceAppointment(Id = serviceAppointments[1].Id, Description = 'Ny beskrivelse'),
                new ServiceAppointment(Id = serviceAppointments[2].Id, Street = 'Uten TL-formidler')
            };
        }
        Test.stopTest();

        System.assertEquals(0, getNavChangeNotifications(serviceAppointments).size(), 'Expected no notifications');
    }

    @IsTest
    private static void changesByOtherProfileTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User otherUser = insertUserWithProfile('annen', 'System Administrator');
        List<ServiceAppointment> serviceAppointments = acceptServiceAppointments(recipient);

        Test.startTest();
        System.runAs(otherUser) {
            update new ServiceAppointment(Id = serviceAppointments[0].Id, Street = 'Nygata 2');
        }
        Test.stopTest();

        System.assertEquals(0, getNavChangeNotifications(serviceAppointments).size(), 'Expected no notifications');
    }

    @IsTest
    private static void changesByServiceProviderTest() {
        User recipient = [SELECT Id FROM User WHERE LastName = 'user' LIMIT 1];
        User serviceProvider = insertUserWithProfile('tlform', 'HOT Tolk Tjenesteleverandør');
        List<ServiceAppointment> serviceAppointments = acceptServiceAppointments(recipient);
        insert new ServiceAppointmentShare(
            ParentId = serviceAppointments[0].Id,
            UserOrGroupId = serviceProvider.Id,
            AccessLevel = 'Edit'
        );

        Test.startTest();
        System.runAs(serviceProvider) {
            update new ServiceAppointment(Id = serviceAppointments[0].Id, Street = 'Nygata 2');
        }
        Test.stopTest();

        System.assertEquals(0, getNavChangeNotifications(serviceAppointments).size(), 'Expected no notifications');
    }

    private static User insertUserWithProfile(String lastName, String profileName) {
        myTriggers.disable(UserPermissionSetAssignmentHandler.class);
        List<Profile> profiles = [SELECT Id, UserType FROM Profile WHERE Name = :profileName];
        if (profiles.isEmpty()) {
            // Profilen finnes ikke i alle orger
            profiles = [SELECT Id, UserType FROM Profile WHERE Id = :UserInfo.getProfileId()];
        }
        User user = HOT_TestDataFactory.createUser(lastName, profiles[0]);
        if (profiles[0].UserType != 'Standard') {
            user.ContactId = createPortalContactId();
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert user;
        }
        assignPermissionSet(user.Id, profiles[0].UserType == 'Standard' ? 'HOT_Admin' : 'HOT_Tolk_Tjenesteleverandor');
        return user;
    }

    private static void assignPermissionSet(Id userId, String permissionSetName) {
        myTriggers.disable(UserPermissionSetAssignmentHandler.class);
        PermissionSet permissionSet = [SELECT Id FROM PermissionSet WHERE Name = :permissionSetName LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new PermissionSetAssignment(AssigneeId = userId, PermissionSetId = permissionSet.Id);
        }
    }

    private static Id createPortalContactId() {
        // Eieren av kontoen må ha en rolle for at det skal kunne opprettes en portalbruker
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserRole role = new UserRole(Name = 'Test Rolle', DeveloperName = 'Test_Rolle');
            insert role;
            update new User(Id = UserInfo.getUserId(), UserRoleId = role.Id);
        }
        Person__c person = new Person__c(
            Name = '1',
            INT_FirstName__c = 'Person',
            INT_LastName__c = '1',
            INT_Confidential__c = 'UGRADERT'
        );
        insert person;
        return [SELECT PersonContactId FROM Account WHERE CRM_Person__c = :person.Id LIMIT 1].PersonContactId;
    }

    private static List<ServiceAppointment> acceptServiceAppointments(User recipient) {
        List<ServiceAppointment> serviceAppointments = [
            SELECT Id, AppointmentNumber
            FROM ServiceAppointment
            WHERE Subject = 'subject'
            ORDER BY AppointmentNumber
        ];
        for (ServiceAppointment sa : serviceAppointments) {
            sa.HOT_TjenesteleverandorStatus__c = 'Accepted';
            sa.HOT_TLDispatcher__c = recipient.Id;
            sa.EarliestStartTime = ORDERED_START;
            sa.DueDate = ORDERED_END;
            sa.Street = 'Gamlegata 1';
            sa.PostalCode = '0150';
            sa.City = 'Oslo';
        }
        update serviceAppointments;
        System.assertEquals(
            0,
            getNavChangeNotifications(serviceAppointments).size(),
            'There should be no notifications before the Nav change'
        );
        return serviceAppointments;
    }

    private static List<HOT_Notification__c> getNavChangeNotifications(List<ServiceAppointment> serviceAppointments) {
        Set<String> serviceAppointmentIds = new Set<String>();
        for (ServiceAppointment sa : serviceAppointments) {
            serviceAppointmentIds.add(sa.Id);
        }
        return [
            SELECT HOT_Subject__c, HOT_NotificationText__c, HOT_RelatedObjectType__c, Tjenesteleverandor__c
            FROM HOT_Notification__c
            WHERE HOT_RelatedObject__c IN :serviceAppointmentIds AND Tjenesteleverandor__c != NULL
        ];
    }

    private static void assertNavChangeNotification(ServiceAppointment sa, User recipient, String expectedText) {
        List<HOT_Notification__c> notifications = getNavChangeNotifications(new List<ServiceAppointment>{ sa });
        if ([SELECT COUNT() FROM Profile WHERE Name = :NAV_DISPATCHER_PROFILE] == 0) {
            System.assertEquals(
                0,
                notifications.size(),
                'Only the Nav dispatcher profile should trigger notifications'
            );
            return;
        }
        System.assertEquals(1, notifications.size(), 'Expected exactly one notification per service appointment');
        System.assertEquals(recipient.Id, notifications[0].Tjenesteleverandor__c, 'Wrong recipient');
        System.assertEquals('serviceAppointment', notifications[0].HOT_RelatedObjectType__c, 'Wrong related type');
        System.assertEquals(
            'Nav har gjort endring på oppdraget ' + sa.AppointmentNumber,
            notifications[0].HOT_Subject__c,
            'Wrong title'
        );
        System.assertEquals(expectedText, notifications[0].HOT_NotificationText__c, 'Wrong text');
    }
}
