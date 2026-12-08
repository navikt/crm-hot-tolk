@isTest
private class HOT_InvoiceControllerTest {
    @TestSetup
    static void makeData() {
        OperatingHours operatingHours = HOT_TestDataFactory.createOperatingHours();
        insert operatingHours;
        ServiceTerritory serviceTerritory = HOT_TestDataFactory.createServiceTerritory(operatingHours);
        insert serviceTerritory;

        Profile profile = [SELECT Id FROM Profile WHERE Name = 'Standard User' OR Name = 'Standardbruker' LIMIT 1];
        User user = HOT_TestDataFactory.createUser('user', profile);
        insert user;
        Account acc = new Account();
        acc.Name = 'Test account';
        insert acc;
        ServiceResource serviceResource = HOT_TestDataFactory.createServiceResource(user.Id);
        serviceResource.Name = 'Test Service Resource';
        serviceResource.HOT_IsFreelanceInterpreter__c = false;
        serviceResource.HOT_IsEmployedInterpreter__c = true;
        serviceResource.AccountId = acc.Id;
        insert serviceResource;
        ServiceTerritoryMember serviceTerritoryMember = HOT_TestDataFactory.createServiceTerritoryMember(
            serviceResource,
            serviceTerritory
        );
        insert serviceTerritoryMember;

        HOT_Resource__c resource = new HOT_Resource__c();
        resource.Name = 'Test';
        resource.Service_Resource__c = serviceResource.Id;
        insert resource;

        HOT_ResourceMember__c resourceMember = new HOT_ResourceMember__c();
        resourceMember.Resource__c = resource.Id;
        resourceMember.Service_Resource__c = serviceResource.Id;
        insert resourceMember;

        WorkType workType = HOT_TestDataFactory.createWorkType();
        insert WorkType;
        HOT_Request__c request = HOT_TestDataFactory.createRequest('TEST', workType);
        request.PreferredResource1__c = resource.Id;
        request.IsOtherEconomicProvicer__c = true;
        insert request;
        request.Status__c = 'Godkjent';
        update request;

        //sr 2

        User user2 = HOT_TestDataFactory.createUser('user2', profile);
        insert user2;
        Account acc2 = new Account();
        acc2.Name = 'Test account 2';
        insert acc2;
        ServiceResource serviceResource2 = HOT_TestDataFactory.createServiceResource(user2.Id);
        serviceResource2.Name = 'Test Service Resource 2';
        serviceResource2.HOT_IsFreelanceInterpreter__c = false;
        serviceResource2.HOT_IsEmployedInterpreter__c = true;
        serviceResource2.AccountId = acc2.Id;
        insert serviceResource2;
        ServiceTerritoryMember serviceTerritoryMember2 = HOT_TestDataFactory.createServiceTerritoryMember(
            serviceResource2,
            serviceTerritory
        );
        insert serviceTerritoryMember2;

        HOT_Resource__c resource2 = new HOT_Resource__c();
        resource2.Name = 'Test';
        resource2.Service_Resource__c = serviceResource2.Id;
        insert resource2;

        HOT_ResourceMember__c resourceMember2 = new HOT_ResourceMember__c();
        resourceMember2.Resource__c = resource2.Id;
        resourceMember2.Service_Resource__c = serviceResource2.Id;
        insert resourceMember2;
    }
    @IsTest
    static void createInvoiceOnDispatchTest() {
        ServiceResource serviceResource = [SELECT Id FROM ServiceResource LIMIT 1];
        ServiceAppointment serviceAppointment = [SELECT Id FROM ServiceAppointment LIMIT 1];
        AssignedResource ar = HOT_TestDataFactory.createAssignedResource(serviceAppointment.Id, serviceResource.Id);
        insert ar;
        Test.startTest();
        serviceAppointment.Status = 'Dispatched';
        update serviceAppointment;
        Test.stopTest();
        List<HOT_Invoice__c> invoices = [
            SELECT Id
            FROM HOT_Invoice__c
            WHERE ServiceAppointment__c = :serviceAppointment.Id
        ];
        System.assertEquals(
            1,
            invoices.size(),
            'Det skulle blitt opprettet én invoice når en Service Appointment blir dispatched'
        );
    }
    @IsTest
    static void updateInvoiceOnChangedDispatchTest() {
        ServiceResource serviceResource = [SELECT Id FROM ServiceResource WHERE Name = 'Test Service Resource' LIMIT 1];
        ServiceAppointment serviceAppointment = [SELECT Id FROM ServiceAppointment LIMIT 1];
        AssignedResource ar = HOT_TestDataFactory.createAssignedResource(serviceAppointment.Id, serviceResource.Id);
        insert ar;
        // Test.startTest();
        serviceAppointment.Status = 'Dispatched';
        update serviceAppointment;
        //Test.stopTest();
        List<HOT_Invoice__c> invoices = [
            SELECT Id
            FROM HOT_Invoice__c
            WHERE ServiceAppointment__c = :serviceAppointment.Id AND ServiceResource__c = :serviceResource.Id
        ];
        System.assertEquals(
            1,
            invoices.size(),
            'Det skulle blitt opprettet én invoice når en Service Appointment blir dispatched'
        );

        Test.startTest();
        HOT_Invoice__c invoice = [
            SELECT Id
            FROM HOT_Invoice__c
            WHERE ServiceAppointment__c = :serviceAppointment.Id
            LIMIT 1
        ];
        update new HOT_Invoice__c(
            Id = invoice.Id,
            SubsistenceAllowanceDay1__c = 'Reise u/ overnatting 6-12 timer',
            SubsistenceAllowanceDay2__c = 'Reise u/ overnatting 6-12 timer',
            SubsistenceAllowanceDay3__c = 'Reise u/ overnatting 6-12 timer',
            SubsistenceAllowanceDay4__c = 'Reise u/ overnatting 6-12 timer',
            SubsistenceAllowanceDay5__c = 'Reise u/ overnatting 6-12 timer',
            ExpenseTypeA__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeAAmount__c = 100,
            ExpenseTypeB__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeBAmount__c = 100,
            ExpenseTypeC__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeCAmount__c = 100,
            ExpenseTypeD__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeDAmount__c = 100,
            ExpenseTypeE__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeEAmount__c = 100,
            ExpenseTypeF__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeFAmount__c = 100,
            ExpenseTypeG__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeGAmount__c = 100,
            ExpenseTypeH__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeHAmount__c = 100,
            ExpenseTypeI__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeIAmount__c = 100,
            ExpenseTypeJ__c = '01 Taxi, beste kl.skip, 1.kl.tog/soveplass (*kr*)',
            ExpenseTypeJAmount__c = 100,
            ActualStartTimeHour__c = 9,
            ActualStartTimeMinutes__c = 15,
            ActualEndTimeHour__c = 10,
            ActualEndTimeMinutes__c = 30,
            AppointmentAttendanceAddress__c = 'Previous interpreter address',
            HasSubsistenceAllowance__c = true,
            PreparationTimeHour__c = 1,
            PreparationTimeMinutes__c = 30
        );

        ServiceResource serviceResource2 = [
            SELECT Id
            FROM ServiceResource
            WHERE Name = 'Test Service Resource 2'
            LIMIT 1
        ];

        ar.ServiceResourceId = serviceResource2.Id;
        update ar;
        Test.stopTest();

        List<HOT_Invoice__c> updatedInvoices = [
            SELECT
                Id,
                SubsistenceAllowanceDay1__c,
                SubsistenceAllowanceDay2__c,
                SubsistenceAllowanceDay3__c,
                SubsistenceAllowanceDay4__c,
                SubsistenceAllowanceDay5__c,
                ExpenseTypeA__c,
                ExpenseTypeAAmount__c,
                ExpenseTypeB__c,
                ExpenseTypeBAmount__c,
                ExpenseTypeC__c,
                ExpenseTypeCAmount__c,
                ExpenseTypeD__c,
                ExpenseTypeDAmount__c,
                ExpenseTypeE__c,
                ExpenseTypeEAmount__c,
                ExpenseTypeF__c,
                ExpenseTypeFAmount__c,
                ExpenseTypeG__c,
                ExpenseTypeGAmount__c,
                ExpenseTypeH__c,
                ExpenseTypeHAmount__c,
                ExpenseTypeI__c,
                ExpenseTypeIAmount__c,
                ExpenseTypeJ__c,
                ExpenseTypeJAmount__c,
                ActualStartTimeHour__c,
                ActualStartTimeMinutes__c,
                ActualEndTimeHour__c,
                ActualEndTimeMinutes__c,
                AppointmentAttendanceAddress__c,
                HasSubsistenceAllowance__c,
                PreparationTimeHour__c,
                PreparationTimeMinutes__c
            FROM HOT_Invoice__c
            WHERE ServiceAppointment__c = :serviceAppointment.Id AND ServiceResource__c = :serviceResource2.Id
        ];
        System.assertEquals(1, updatedInvoices.size(), 'Invoice skulle blitt oppdatert med ny tjenesteressurs.');
        HOT_Invoice__c updatedInvoice = updatedInvoices[0];
        System.assertEquals(
            new List<Object>{
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                false,
                null,
                null
            },
            new List<Object>{
                updatedInvoice.SubsistenceAllowanceDay1__c,
                updatedInvoice.SubsistenceAllowanceDay2__c,
                updatedInvoice.SubsistenceAllowanceDay3__c,
                updatedInvoice.SubsistenceAllowanceDay4__c,
                updatedInvoice.SubsistenceAllowanceDay5__c,
                updatedInvoice.ExpenseTypeA__c,
                updatedInvoice.ExpenseTypeAAmount__c,
                updatedInvoice.ExpenseTypeB__c,
                updatedInvoice.ExpenseTypeBAmount__c,
                updatedInvoice.ExpenseTypeC__c,
                updatedInvoice.ExpenseTypeCAmount__c,
                updatedInvoice.ExpenseTypeD__c,
                updatedInvoice.ExpenseTypeDAmount__c,
                updatedInvoice.ExpenseTypeE__c,
                updatedInvoice.ExpenseTypeEAmount__c,
                updatedInvoice.ExpenseTypeF__c,
                updatedInvoice.ExpenseTypeFAmount__c,
                updatedInvoice.ExpenseTypeG__c,
                updatedInvoice.ExpenseTypeGAmount__c,
                updatedInvoice.ExpenseTypeH__c,
                updatedInvoice.ExpenseTypeHAmount__c,
                updatedInvoice.ExpenseTypeI__c,
                updatedInvoice.ExpenseTypeIAmount__c,
                updatedInvoice.ExpenseTypeJ__c,
                updatedInvoice.ExpenseTypeJAmount__c,
                updatedInvoice.ActualStartTimeHour__c,
                updatedInvoice.ActualStartTimeMinutes__c,
                updatedInvoice.ActualEndTimeHour__c,
                updatedInvoice.ActualEndTimeMinutes__c,
                updatedInvoice.AppointmentAttendanceAddress__c,
                updatedInvoice.HasSubsistenceAllowance__c,
                updatedInvoice.PreparationTimeHour__c,
                updatedInvoice.PreparationTimeMinutes__c
            },
            'Reassigning an invoice should clear all fields entered by the previous interpreter.'
        );
    }
    @IsTest
    static void invoiceHoursUseNorwayTime() {
        ServiceAppointment appointment = [
            SELECT Id, HOT_WorkOrderID__c
            FROM ServiceAppointment
            LIMIT 1
        ];
        HOT_Invoice__c invoice = new HOT_Invoice__c(
            ServiceAppointment__c = appointment.Id,
            WorkOrder__c = appointment.HOT_WorkOrderID__c
        );
        insert invoice;

        List<Datetime> starts = new List<Datetime>{
            Datetime.newInstanceGmt(2026, 1, 15, 8, 0, 0),
            Datetime.newInstanceGmt(2026, 7, 15, 7, 0, 0),
            Datetime.newInstanceGmt(2026, 3, 29, 0, 59, 0),
            Datetime.newInstanceGmt(2026, 3, 29, 1, 0, 0),
            Datetime.newInstanceGmt(2026, 10, 25, 0, 59, 0),
            Datetime.newInstanceGmt(2026, 10, 25, 1, 0, 0),
            Datetime.newInstanceGmt(2027, 3, 28, 0, 59, 0),
            Datetime.newInstanceGmt(2026, 7, 15, 22, 0, 0),
            Datetime.newInstanceGmt(2024, 12, 31, 23, 0, 0)
        };
        List<Datetime> ends = new List<Datetime>{
            Datetime.newInstanceGmt(2026, 1, 15, 9, 0, 0),
            Datetime.newInstanceGmt(2026, 7, 15, 8, 0, 0),
            Datetime.newInstanceGmt(2026, 3, 29, 1, 0, 0),
            Datetime.newInstanceGmt(2026, 3, 29, 1, 1, 0),
            Datetime.newInstanceGmt(2026, 10, 25, 1, 0, 0),
            Datetime.newInstanceGmt(2026, 10, 25, 1, 1, 0),
            Datetime.newInstanceGmt(2027, 3, 28, 1, 0, 0),
            Datetime.newInstanceGmt(2026, 7, 15, 23, 0, 0),
            Datetime.newInstanceGmt(2025, 1, 1, 0, 0, 0)
        };
        List<Integer> expectedStarts = new List<Integer>{ 9, 9, 1, 3, 2, 2, 1, 0, 0 };
        List<Integer> expectedEnds = new List<Integer>{ 10, 10, 3, 3, 2, 2, 3, 1, 1 };

        for (Integer i = 0; i < starts.size(); i++) {
            appointment.ActualStartTime = starts[i];
            appointment.ActualEndTime = ends[i];
            update appointment;
            invoice = [
                SELECT ActualStartTimeHour__c, ActualEndTimeHour__c
                FROM HOT_Invoice__c
                WHERE Id = :invoice.Id
            ];
            System.assertEquals(expectedStarts[i], invoice.ActualStartTimeHour__c, 'Start hour at ' + starts[i]);
            System.assertEquals(expectedEnds[i], invoice.ActualEndTimeHour__c, 'End hour at ' + ends[i]);
        }

        appointment.ActualStartTime = null;
        appointment.ActualEndTime = null;
        update appointment;
        invoice = [
            SELECT ActualStartTimeHour__c, ActualEndTimeHour__c
            FROM HOT_Invoice__c
            WHERE Id = :invoice.Id
        ];
        System.assertEquals(null, invoice.ActualStartTimeHour__c);
        System.assertEquals(null, invoice.ActualEndTimeHour__c);
    }

    @IsTest
    static void notifyAboutInvoiceOnSaStatusChangedTest() {
        ServiceResource serviceResource = [SELECT Id FROM ServiceResource LIMIT 1];
        ServiceAppointment serviceAppointment = [SELECT Id FROM ServiceAppointment LIMIT 1];
        AssignedResource ar = HOT_TestDataFactory.createAssignedResource(serviceAppointment.Id, serviceResource.Id);
        insert ar;

        serviceAppointment.Status = 'Dispatched';
        update serviceAppointment;

        Test.startTest();
        serviceAppointment.Status = 'Completed';
        update serviceAppointment;
        Test.stopTest();
        List<HOT_Invoice__c> invoice = [
            SELECT Id
            FROM HOT_Invoice__c
            WHERE ServiceAppointment__c = :serviceAppointment.Id
        ];
        List<HOT_Notification__c> notifications = [
            SELECT Id
            FROM HOT_Notification__c
            WHERE HOT_RelatedObject__c = :invoice[0].Id
        ];
        System.assertEquals(
            1,
            notifications.size(),
            'Det skulle blitt opprettet en notification for invoice når en Service Appointment blir completed'
        );
    }
}
