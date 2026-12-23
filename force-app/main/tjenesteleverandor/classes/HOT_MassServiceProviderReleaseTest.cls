@IsTest
private class HOT_MassServiceProviderReleaseTest {
    @TestSetup
    static void createAppointments() {
        Profile adminProfile = [
            SELECT Id
            FROM Profile
            WHERE Name IN ('System Administrator', 'Systemadministrator')
            LIMIT 1
        ];
        User admin = HOT_TestDataFactory.createUser('MassRel', adminProfile);
        admin.Username = 'mass-release-' + UserInfo.getOrganizationId() + '@test.nav.no';
        List<PermissionSet> permissionSets = [
            SELECT Id
            FROM PermissionSet
            WHERE Name IN ('HOT_Admin', 'FSL_Admin_Permissions')
        ];
        myTriggers.disable(UserPermissionSetAssignmentHandler.class);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert admin;
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet permissionSet : permissionSets) {
                assignments.add(new PermissionSetAssignment(AssigneeId = admin.Id, PermissionSetId = permissionSet.Id));
            }
            assignments.add(
                new PermissionSetAssignment(AssigneeId = admin.Id, PermissionSetId = createReleasePermissions())
            );
            insert assignments;
        }

        System.runAs(admin) {
            WorkType workType = HOT_TestDataFactory.createWorkType();
            insert workType;
            HOT_Request__c request = HOT_TestDataFactory.createRequest('Mass release', workType);
            insert request;
            WorkOrder order = HOT_TestDataFactory.createWorkOrder(request, workType);
            insert order;
            WorkOrderLineItem line = HOT_TestDataFactory.createWorkOrderLineItem(order, workType);
            insert line;
            List<ServiceAppointment> appointments = new List<ServiceAppointment>();
            for (Integer i = 0; i < 6; i++) {
                ServiceAppointment appointment = HOT_TestDataFactory.createServiceAppointment(line);
                appointment.Subject = 'Mass release ' + i;
                appointment.WorkTypeId = workType.Id;
                appointment.HOT_MessageToServiceProvider__c = 'Existing ' + i;
                appointments.add(appointment);
            }
            appointments[1].HOT_FreelanceSubject__c = 'Existing freelance subject';
            insert appointments;
        }
    }

    private static Id createReleasePermissions() {
        PermissionSet permissions = new PermissionSet(Name = 'HOT_MassReleaseTest', Label = 'Mass Release Test');
        insert permissions;
        insert new ObjectPermissions(
            ParentId = permissions.Id,
            SObjectType = 'ServiceAppointment',
            PermissionsRead = true,
            PermissionsEdit = true
        );
        List<FieldPermissions> fields = new List<FieldPermissions>();
        for (
            String field : new List<String>{
                'HOT_IsReleasedToTjenesteleverandor__c',
                'HOT_TjenesteleverandorStatus__c',
                'HOT_FreelanceSubject__c',
                'HOT_MessageToServiceProvider__c'
            }
        ) {
            fields.add(
                new FieldPermissions(
                    ParentId = permissions.Id,
                    SObjectType = 'ServiceAppointment',
                    Field = 'ServiceAppointment.' + field,
                    PermissionsRead = true,
                    PermissionsEdit = true
                )
            );
        }
        insert fields;
        return permissions.Id;
    }

    @IsTest
    static void reviewsThenReleasesEligibleAppointmentsWithTheirOwnNotes() {
        List<ServiceAppointment> selected = [
            SELECT Id, Subject, AppointmentNumber, HOT_FreelanceSubject__c
            FROM ServiceAppointment
            WHERE Subject LIKE 'Mass release %'
            ORDER BY Subject
        ];
        Assert.areEqual(6, selected.size());
        Assert.areEqual('Existing freelance subject', selected[1].HOT_FreelanceSubject__c, selected[1].Subject);
        User admin = [SELECT Id FROM User WHERE Alias = 'MassRel' LIMIT 1];
        System.runAs(admin) {
            configureCancelTransition();
            update new List<ServiceAppointment>{
                new ServiceAppointment(Id = selected[2].Id, Status = 'Canceled'),
                new ServiceAppointment(Id = selected[3].Id, HOT_IsReleasedToTjenesteleverandor__c = true)
            };
            HOT_MassServiceProviderRelease.Request request = new HOT_MassServiceProviderRelease.Request();
            request.appointmentIds = new List<Id>{
                selected[0].Id,
                selected[1].Id,
                selected[2].Id,
                selected[3].Id,
                selected[4].Id,
                selected[5].Id
            };
            HOT_MassServiceProviderRelease.Result preview = process(request);
            Assert.areEqual(4, preview.eligibleIds.size());
            Assert.isFalse(preview.eligibleIds.contains(selected[2].Id), 'Status must be None');
            Assert.isFalse(preview.eligibleIds.contains(selected[3].Id));
            Assert.isTrue(preview.reviewRows.contains('Oppdraget er allerede overført til leverandør.'));
            Assert.isTrue(preview.reviewRows.contains('Oppdraget kan ikke frigis med gjeldende status.'));
            Assert.isTrue(preview.reviewRows.contains('"HOT_WorkTypeName__c":"workTypeName"'));
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM ServiceAppointment WHERE HOT_IsReleasedToTjenesteleverandor__c = TRUE]
            );

            update new List<ServiceAppointment>{
                new ServiceAppointment(Id = selected[4].Id, HOT_IsReleasedToTjenesteleverandor__c = true),
                new ServiceAppointment(Id = selected[5].Id, Status = 'Canceled')
            };
            request.appointmentIds = preview.eligibleIds;
            request.confirmRelease = true;
            request.editedNotes = JSON.serialize(
                new Map<String, String>{
                    String.valueOf(selected[0].Id) => 'New message for appointment zero',
                    String.valueOf(selected[1].Id) => null,
                    String.valueOf(selected[4].Id) => 'Must not overwrite an already released appointment',
                    String.valueOf(selected[5].Id) => 'Must not update an appointment with a blocked status'
                }
            );
            HOT_MassServiceProviderRelease.Result confirmation = process(request);
            Assert.isTrue(
                confirmation.message.startsWith('Antall oppdrag frigitt til tjenesteleverandør: 2 '),
                confirmation.message
            );
            Assert.isTrue(
                confirmation.message.contains(
                    selected[4].AppointmentNumber + ': Oppdraget er allerede overført til leverandør.'
                ),
                confirmation.message
            );
            Assert.isTrue(
                confirmation.message.contains(
                    selected[5].AppointmentNumber + ': Oppdraget kan ikke frigis med gjeldende status.'
                ),
                confirmation.message
            );
        }

        Map<Id, ServiceAppointment> actualById = new Map<Id, ServiceAppointment>(
            [
                SELECT
                    Id,
                    Subject,
                    HOT_IsReleasedToTjenesteleverandor__c,
                    HOT_TjenesteleverandorStatus__c,
                    HOT_FreelanceSubject__c,
                    HOT_MessageToServiceProvider__c
                FROM ServiceAppointment
                WHERE Id IN :selected
            ]
        );
        List<ServiceAppointment> actual = new List<ServiceAppointment>();
        for (Integer i = 0; i < selected.size(); i++) {
            ServiceAppointment appointment = actualById.get(selected[i].Id);
            Assert.isNotNull(appointment, selected[i].Subject);
            actual.add(appointment);
            if (i < 2) {
                Assert.areEqual('Transferred', appointment.HOT_TjenesteleverandorStatus__c);
            }
        }
        Assert.isTrue(actual[0].HOT_IsReleasedToTjenesteleverandor__c, 'Eligible appointment must be released');
        Assert.isTrue(actual[1].HOT_IsReleasedToTjenesteleverandor__c, 'Eligible appointment must be released');
        Assert.isFalse(actual[2].HOT_IsReleasedToTjenesteleverandor__c, 'Canceled before review');
        Assert.isTrue(actual[3].HOT_IsReleasedToTjenesteleverandor__c, 'Already released before review');
        Assert.isTrue(actual[4].HOT_IsReleasedToTjenesteleverandor__c, 'Already released before confirmation');
        Assert.isFalse(actual[5].HOT_IsReleasedToTjenesteleverandor__c, 'Canceled before confirmation');
        Assert.areEqual(actual[0].Subject, actual[0].HOT_FreelanceSubject__c);
        Assert.areEqual('Existing freelance subject', actual[1].HOT_FreelanceSubject__c);
        Assert.areEqual('New message for appointment zero', actual[0].HOT_MessageToServiceProvider__c);
        Assert.isNull(actual[1].HOT_MessageToServiceProvider__c);
        Assert.areEqual('Existing 2', actual[2].HOT_MessageToServiceProvider__c);
        Assert.areEqual('Existing 3', actual[3].HOT_MessageToServiceProvider__c);
        Assert.areEqual('Existing 4', actual[4].HOT_MessageToServiceProvider__c);
        Assert.areEqual('Existing 5', actual[5].HOT_MessageToServiceProvider__c);
    }

    @IsTest
    static void deniesNonAdministratorBeforeProcessingSelection() {
        Profile standardProfile = [SELECT Id FROM Profile WHERE Name IN ('Standard User', 'Standardbruker') LIMIT 1];
        User standardUser = HOT_TestDataFactory.createUser('MassStd', standardProfile);
        standardUser.Username = 'mass-release-standard-' + UserInfo.getOrganizationId() + '@test.nav.no';
        insert standardUser;
        System.runAs(standardUser) {
            HOT_MassServiceProviderRelease.Request request = new HOT_MassServiceProviderRelease.Request();
            request.confirmRelease = true;
            try {
                process(request);
                Assert.fail('A non-administrator must not release appointments');
            } catch (HOT_MassServiceProviderRelease.ReleaseException error) {
                Assert.areEqual('Du har ikke tillatelse til å gjøre dette', error.getMessage());
            }
        }
    }

    private static HOT_MassServiceProviderRelease.Result process(HOT_MassServiceProviderRelease.Request request) {
        return HOT_MassServiceProviderRelease.processSelection(
            new List<HOT_MassServiceProviderRelease.Request>{ request }
        )[0];
    }

    private static void configureCancelTransition() {
        Type stubType = Type.forName('FSL_TestStub');
        if (stubType != null) {
            ((Callable) stubType.newInstance())
                .call(
                    'addStatusTransition',
                    new Map<String, Object>{ 'fromStatus' => 'None', 'toStatus' => 'Canceled' }
                );
        }
    }
}
