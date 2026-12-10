@IsTest
private class HOT_SearchControllerTest {
    @TestSetup
    static void setupData() {
        WorkType workType = HOT_TestDataFactory.createWorkType('search');
        insert workType;
        HOT_Request__c request = HOT_TestDataFactory.createRequest('search', workType);
        insert request;
        WorkOrder workOrder = HOT_TestDataFactory.createWorkOrder(request, workType);
        insert workOrder;
        WorkOrderLineItem lineItem = HOT_TestDataFactory.createWorkOrderLineItem(workOrder, workType);
        insert lineItem;
        ServiceAppointment appointment = HOT_TestDataFactory.createServiceAppointment(lineItem);
        appointment.Subject = 'Search meeting';
        appointment.HOT_FreelanceSubject__c = 'Freelance interpretation';
        appointment.SchedStartTime = appointment.EarliestStartTime;
        appointment.SchedEndTime = appointment.DueDate;
        insert appointment;
        Thread__c thread = HOT_TestDataFactory.createThread('HOT_TJENESTELEVERANDOR-FORMIDLER');
        thread.CRM_Related_Object__c = appointment.Id;
        thread.HOT_ServiceAppointment__c = appointment.Id;
        insert thread;
        ServiceResource resource = HOT_TestDataFactory.createServiceResource(UserInfo.getUserId());
        resource.Name = 'Search interpreter';
        insert resource;
    }

    @IsTest
    static void searchesConfiguredFieldsAndReturnsOnlyDisplayFields() {
        ServiceAppointment appointment = [
            SELECT Id, AppointmentNumber, toLabel(Status), SchedStartTime, SchedEndTime
            FROM ServiceAppointment
            WHERE HOT_FreelanceSubject__c = 'Freelance interpretation'
            LIMIT 1
        ];
        Id threadId = [
            SELECT Id
            FROM Thread__c
            WHERE HOT_ServiceAppointment__c = :appointment.Id
            LIMIT 1
        ]
        .Id;
        Test.startTest();
        for (String term : new List<String>{ 'interpretation', appointment.AppointmentNumber }) {
            List<HOT_SearchController.SearchCategory> categories = HOT_SearchController.search(term, null, null);
            System.assertEquals(3, categories.size());
            System.assertEquals('Oppdrag', categories[0].label);
            System.assertEquals('Samtaler', categories[1].label);
            System.assertEquals(1, categories[0].records.size());
            System.assertEquals(1, categories[0].totalCount);
            System.assertEquals(1, categories[1].records.size());
            System.assertEquals(appointment.Id, categories[0].records[0].id);
            System.assertEquals(threadId, categories[1].records[0].id);
            System.assertEquals(
                'Freelance interpretation',
                categories[0].records[0].fields.get('HOT_FreelanceSubject__c')
            );
            System.assertEquals(appointment.SchedStartTime, categories[0].records[0].fields.get('SchedStartTime'));
            System.assertEquals(appointment.SchedEndTime, categories[0].records[0].fields.get('SchedEndTime'));
            System.assertEquals(
                appointment.AppointmentNumber,
                categories[0].records[0].fields.get('AppointmentNumber')
            );
            System.assertEquals(appointment.Status, categories[0].records[0].fields.get('Status'));
            System.assertEquals(5, categories[0].records[0].fields.size());
            System.assertEquals(
                'HOT_TJENESTELEVERANDOR-FORMIDLER',
                categories[1].records[0].fields.get('CRM_Thread_Type__c')
            );
            System.assertEquals(
                'Freelance interpretation',
                categories[1].records[0].fields.get('HOT_ServiceAppointment__r.HOT_FreelanceSubject__c')
            );
            System.assertEquals(
                appointment.AppointmentNumber,
                categories[1].records[0].fields.get('HOT_ServiceAppointment__r.AppointmentNumber')
            );
            System.assertEquals(3, categories[1].records[0].fields.size());
        }
        Test.stopTest();
    }

    @IsTest
    static void subjectMatchesAppointmentsAndThreadsAndObjectFiltersRestrictQueries() {
        Test.startTest();
        List<HOT_SearchController.SearchCategory> categories = HOT_SearchController.search('meeting', null, null);
        System.assertEquals(1, categories[0].records.size(), 'Subject is searchable directly on appointments.');
        System.assertEquals(1, categories[0].totalCount);
        System.assertEquals(1, categories[1].records.size(), 'Subject is searchable through the thread relationship.');
        System.assertEquals(0, categories[2].records.size());
        List<HOT_SearchController.SearchCategory> filtered = HOT_SearchController.search(
            'interpretation',
            new List<String>{ 'Thread__c' },
            null
        );
        System.assertEquals(1, filtered.size());
        System.assertEquals('Thread__c', filtered[0].objectType);
        Test.stopTest();
    }

    @IsTest
    static void searchesResourceNameAndReturnsOnlyName() {
        Test.startTest();
        List<HOT_SearchController.SearchCategory> categories = HOT_SearchController.search(
            ' Sea ',
            new List<String>{ 'ServiceResource' },
            null
        );
        Test.stopTest();
        System.assertEquals(1, categories.size());
        System.assertEquals('Tjenesteressurser', categories[0].label);
        System.assertEquals(1, categories[0].records.size());
        System.assertEquals(1, categories[0].totalCount);
        System.assertEquals(new Map<String, Object>{ 'Name' => 'Search interpreter' }, categories[0].records[0].fields);
    }

    @IsTest
    static void searchesAppointmentFieldsNotThreadSubject() {
        Thread__c thread = [
            SELECT Id
            FROM Thread__c
            WHERE HOT_ServiceAppointment__r.HOT_FreelanceSubject__c = 'Freelance interpretation'
            LIMIT 1
        ];
        thread.HOT_Title__c = 'Only on thread';
        thread.HOT_Request__c = null;
        update thread;
        Test.startTest();
        List<HOT_SearchController.SearchCategory> categories = HOT_SearchController.search(
            'Only on thread',
            null,
            null
        );
        Test.stopTest();
        System.assertEquals(0, categories[0].records.size());
        System.assertEquals(0, categories[1].records.size());
    }

    @IsTest
    static void treatsWildcardsAndQuotesAsLiteralText() {
        ServiceAppointment appointment = [
            SELECT Id, Subject
            FROM ServiceAppointment
            WHERE HOT_FreelanceSubject__c = 'Freelance interpretation'
            LIMIT 1
        ];
        appointment.Subject = 'Test appointment';
        appointment.HOT_FreelanceSubject__c = 'Test appointment';
        update appointment;
        Test.startTest();
        List<HOT_SearchController.SearchCategory> matches = HOT_SearchController.search(
            ' Test appointment ',
            null,
            null
        );
        List<HOT_SearchController.SearchCategory> notWildcard = HOT_SearchController.search('%_a', null, null);
        List<HOT_SearchController.SearchCategory> missing = HOT_SearchController.search(
            '\'Test appointment\'',
            null,
            null
        );
        Test.stopTest();
        System.assertEquals(1, matches[0].records.size());
        System.assertEquals(1, matches[1].records.size());
        System.assertEquals(0, notWildcard[0].records.size());
        System.assertEquals(0, missing[0].records.size());
    }

    @IsTest
    static void shortSearchDoesNotQueryAndInvalidCategoryFails() {
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        System.assertEquals(0, HOT_SearchController.search('  ', null, null).size());
        System.assertEquals(0, HOT_SearchController.search(null, null, null).size());
        System.assertEquals(0, HOT_SearchController.search('a', null, null).size());
        System.assertEquals(0, HOT_SearchController.search('ab', null, null).size());
        System.assertEquals(0, HOT_SearchController.search(' ab ', null, null).size());
        System.assertEquals(0, HOT_SearchController.search('meeting', new List<String>(), null).size());
        System.assertEquals(queriesBefore, Limits.getQueries());
        Boolean rejected = false;
        try {
            HOT_SearchController.search('meeting', new List<String>{ 'User' }, null);
        } catch (AuraHandledException e) {
            rejected = true;
        }
        Test.stopTest();
        System.assert(rejected, 'Unsupported categories must fail explicitly.');
    }

    @IsTest
    static void pagesByStartTimeWithUpcomingBeforePastAndNoDuplicates() {
        WorkOrderLineItem lineItem = [SELECT Id FROM WorkOrderLineItem LIMIT 1];
        List<ServiceAppointment> appointments = new List<ServiceAppointment>();
        Datetime baseTime = System.now();
        for (Integer i = 0; i < 12; i++) {
            ServiceAppointment appointment = HOT_TestDataFactory.createServiceAppointment(lineItem);
            appointment.Subject = 'Pagination meeting ' + i;
            appointment.HOT_FreelanceSubject__c = 'Pagination meeting ' + i;
            appointment.EarliestStartTime = baseTime.addDays(i < 7 ? 8 - i : 6 - i);
            appointment.DueDate = appointment.EarliestStartTime.addHours(2);
            appointments.add(appointment);
        }
        appointments[1].EarliestStartTime = appointments[2].EarliestStartTime;
        appointments[1].DueDate = appointments[2].DueDate;
        insert appointments;
        Test.startTest();
        HOT_SearchController.SearchCategory first = HOT_SearchController.search(
            'Pagination meeting',
            new List<String>{ 'ServiceAppointment' },
            null
        )[0];
        HOT_SearchController.SearchCategory second = HOT_SearchController.search(
            'Pagination meeting',
            new List<String>{ 'ServiceAppointment' },
            first.nextId
        )[0];
        HOT_SearchController.SearchCategory third = HOT_SearchController.search(
            'Pagination meeting',
            new List<String>{ 'ServiceAppointment' },
            second.nextId
        )[0];
        Test.stopTest();
        System.assertEquals(5, first.records.size());
        System.assertEquals(12, first.totalCount);
        System.assertEquals(true, first.hasMore);
        System.assertEquals(5, second.records.size());
        System.assertEquals(true, second.hasMore);
        System.assertEquals(2, third.records.size());
        System.assertEquals(false, third.hasMore);
        List<Id> returnedIds = new List<Id>();
        for (
            HOT_SearchController.SearchCategory page : new List<HOT_SearchController.SearchCategory>{
                first,
                second,
                third
            }
        ) {
            for (HOT_SearchController.SearchResult result : page.records) {
                returnedIds.add(result.id);
            }
        }
        System.assertEquals(12, new Set<Id>(returnedIds).size(), 'Pages must not repeat records.');
        List<Id> expectedIds = new List<Id>{
            appointments[6].Id,
            appointments[5].Id,
            appointments[4].Id,
            appointments[3].Id,
            appointments[1].Id,
            appointments[2].Id,
            appointments[0].Id,
            appointments[7].Id,
            appointments[8].Id,
            appointments[9].Id,
            appointments[10].Id,
            appointments[11].Id
        };
        List<Id> tiedIds = new List<Id>{ appointments[1].Id, appointments[2].Id };
        tiedIds.sort();
        expectedIds[4] = tiedIds[0];
        expectedIds[5] = tiedIds[1];
        System.assertEquals(
            expectedIds,
            returnedIds,
            'Upcoming appointments must be nearest first, then past appointments.'
        );
    }
}
