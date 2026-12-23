@IsTest
private class HOT_ServiceAppointmentAccessHandlerTest {
    @IsTest
    private static void testChangingOwnerRestoresAcceptedProviderShare() {
        Group providerGroup = getTjenesteleverandorGroup();
        Group newOwner = TestDataFactory.getQueue('Provider share owner test', 'HOT_ProviderShareOwnerTest', 'ServiceAppointment');
        ServiceAppointment appointment = createServiceAppointment();
        appointment.HOT_TjenesteleverandorStatus__c = 'Accepted';
        update appointment;

        Test.startTest();
        update new ServiceAppointment(Id = appointment.Id, OwnerId = newOwner.Id);
        Test.stopTest();

        Assert.areEqual(1, [
            SELECT COUNT()
            FROM ServiceAppointmentShare
            WHERE
                ParentId = :appointment.Id
                AND UserOrGroupId = :providerGroup.Id
                AND RowCause = 'Manual'
                AND AccessLevel = 'Edit'
        ], 'An accepted appointment must retain provider edit access after an ownership transfer');
    }

    @IsTest
    private static void testTransferredStatusSharesServiceAppointmentWithTjenesteleverandorGroup() {
        Group tjenesteleverandorGroup = getTjenesteleverandorGroup();
        ServiceAppointment serviceAppointment = createServiceAppointment();

        Test.startTest();
        serviceAppointment.HOT_TjenesteleverandorStatus__c = 'Transferred';
        update serviceAppointment;
        Test.stopTest();

        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM ServiceAppointmentShare
                WHERE
                    UserOrGroupId = :tjenesteleverandorGroup.Id
                    AND ParentId = :serviceAppointment.Id
                    AND AccessLevel = 'Read'
                    AND RowCause = 'Manual'
            ],
            'Service Appointment should be shared with tjenesteleverandor group'
        );
    }

    @IsTest
    private static void testChangingFromTransferredToAcceptedGrantsEditAccess() {
        Group tjenesteleverandorGroup = getTjenesteleverandorGroup();
        ServiceAppointment serviceAppointment = createServiceAppointment();

        serviceAppointment.HOT_TjenesteleverandorStatus__c = 'Transferred';
        update serviceAppointment;

        Test.startTest();
        serviceAppointment.HOT_TjenesteleverandorStatus__c = 'Accepted';
        update serviceAppointment;
        Test.stopTest();

        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM ServiceAppointmentShare
                WHERE
                    UserOrGroupId = :tjenesteleverandorGroup.Id
                    AND ParentId = :serviceAppointment.Id
                    AND AccessLevel = 'Edit'
                    AND RowCause = 'Manual'
            ],
            'Accepted appointments should grant edit access to the tjenesteleverandor group'
        );
    }

    @IsTest
    private static void testTransferredRestoresReadAccess() {
        Group tjenesteleverandorGroup = getTjenesteleverandorGroup();
        ServiceAppointment serviceAppointment = createServiceAppointment();
        serviceAppointment.HOT_TjenesteleverandorStatus__c = 'Accepted';
        update serviceAppointment;

        System.Test.startTest();
        serviceAppointment.HOT_TjenesteleverandorStatus__c = 'Transferred';
        update serviceAppointment;
        System.Test.stopTest();

        List<ServiceAppointmentShare> shares = [
            SELECT AccessLevel
            FROM ServiceAppointmentShare
            WHERE
                UserOrGroupId = :tjenesteleverandorGroup.Id
                AND ParentId = :serviceAppointment.Id
                AND RowCause = 'Manual'
        ];
        System.assertEquals(1, shares.size(), 'The group should retain one share');
        System.assertEquals('Read', shares[0].AccessLevel, 'Transferred appointments must not retain edit access');
    }

    @IsTest
    private static void testChangingFromAcceptedToExpiredRemovesTjenesteleverandorGroupShare() {
        Group tjenesteleverandorGroup = getTjenesteleverandorGroup();
        ServiceAppointment serviceAppointment = createServiceAppointment();

        serviceAppointment.HOT_TjenesteleverandorStatus__c = 'Accepted';
        update serviceAppointment;

        Test.startTest();
        serviceAppointment.HOT_TjenesteleverandorStatus__c = 'Expired';
        update serviceAppointment;
        Test.stopTest();

        System.assertEquals(
            0,
            [
                SELECT COUNT()
                FROM ServiceAppointmentShare
                WHERE UserOrGroupId = :tjenesteleverandorGroup.Id AND ParentId = :serviceAppointment.Id
            ],
            'Tjenesteleverandor group share should be removed when status is no longer transferred or accepted'
        );
    }

    @IsTest
    private static void testRepairAcceptedShare() {
        Group tjenesteleverandorGroup = getTjenesteleverandorGroup();
        ServiceAppointment appointment = createServiceAppointment();
        appointment.HOT_TjenesteleverandorStatus__c = 'Accepted';
        update appointment;
        ServiceAppointmentShare existingShare = [
            SELECT Id, AccessLevel
            FROM ServiceAppointmentShare
            WHERE ParentId = :appointment.Id AND UserOrGroupId = :tjenesteleverandorGroup.Id AND RowCause = 'Manual'
        ];
        existingShare.AccessLevel = 'Read';
        update existingShare;

        System.Test.startTest();
        HOT_ServiceAppointmentsSharingService.grantAccessToTjenesteleverandorGroup(new Set<Id>{ appointment.Id });
        HOT_ServiceAppointmentsSharingService.grantAccessToTjenesteleverandorGroup(new Set<Id>{ appointment.Id });
        System.Test.stopTest();

        List<ServiceAppointmentShare> shares = [
            SELECT Id, AccessLevel
            FROM ServiceAppointmentShare
            WHERE ParentId = :appointment.Id AND UserOrGroupId = :tjenesteleverandorGroup.Id AND RowCause = 'Manual'
        ];
        System.assertEquals(1, shares.size(), 'Repairing access must not create duplicate shares');
        System.assertEquals(existingShare.Id, shares[0].Id, 'The existing share should be upgraded');
        System.assertEquals('Edit', shares[0].AccessLevel, 'Accepted appointments require edit access');
    }

    @IsTest
    private static void testRecalculationPreservesAcceptedShare() {
        assertRecalculationRetainsProviderAccess('Accepted', false, 'Edit');
    }

    @IsTest
    private static void testRecalculationRepairsMissingAcceptedShare() {
        assertRecalculationRetainsProviderAccess('Accepted', true, 'Edit');
    }

    @IsTest
    private static void testRecalculationPreservesTransferredShare() {
        assertRecalculationRetainsProviderAccess('Transferred', false, 'Read');
    }

    private static void assertRecalculationRetainsProviderAccess(
        String providerStatus,
        Boolean removeShare,
        String expectedAccess
    ) {
        Group providerGroup = getTjenesteleverandorGroup();
        ServiceAppointment appointment = createServiceAppointment();
        appointment.HOT_TjenesteleverandorStatus__c = providerStatus;
        appointment.HOT_IsRecalculateManualSharing__c = true;
        update appointment;
        ServiceAppointmentShare originalShare = [
            SELECT Id
            FROM ServiceAppointmentShare
            WHERE ParentId = :appointment.Id AND UserOrGroupId = :providerGroup.Id AND RowCause = 'Manual'
        ];
        if (removeShare) {
            delete originalShare;
        }

        Test.startTest();
        Database.executeBatch(new HOT_RecalculateManualSharingBatch(), 10);
        Test.stopTest();

        List<ServiceAppointmentShare> shares = [
            SELECT Id, AccessLevel
            FROM ServiceAppointmentShare
            WHERE ParentId = :appointment.Id AND UserOrGroupId = :providerGroup.Id AND RowCause = 'Manual'
        ];
        Assert.areEqual(1, shares.size(), 'Recalculation must retain or restore the provider share');
        Assert.areEqual(expectedAccess, shares[0].AccessLevel);
        if (!removeShare) {
            Assert.areEqual(originalShare.Id, shares[0].Id, 'Existing provider shares must not be deleted');
        }
        Assert.isFalse([
            SELECT HOT_IsRecalculateManualSharing__c FROM ServiceAppointment WHERE Id = :appointment.Id
        ].HOT_IsRecalculateManualSharing__c);
    }

    @IsTest
    private static void testRecalculationRemovesExpiredProviderShare() {
        Group providerGroup = getTjenesteleverandorGroup();
        ServiceAppointment appointment = createServiceAppointment();
        appointment.HOT_TjenesteleverandorStatus__c = 'Expired';
        appointment.HOT_IsRecalculateManualSharing__c = true;
        update appointment;
        insert new ServiceAppointmentShare(
            ParentId = appointment.Id,
            UserOrGroupId = providerGroup.Id,
            AccessLevel = 'Read',
            RowCause = 'Manual'
        );

        Test.startTest();
        Database.executeBatch(new HOT_RecalculateManualSharingBatch(), 10);
        Test.stopTest();

        Assert.areEqual(0, [
            SELECT COUNT() FROM ServiceAppointmentShare
            WHERE ParentId = :appointment.Id AND UserOrGroupId = :providerGroup.Id AND RowCause = 'Manual'
        ]);
    }

    private static Group getTjenesteleverandorGroup() {
        List<Group> groups = [
            SELECT Id
            FROM Group
            WHERE DeveloperName = 'HOT_Tolk_Tjenesteleverandor' AND Type = 'Regular'
            LIMIT 1
        ];
        System.assertEquals(1, groups.size(), 'Tjenesteleverandor group metadata must be deployed');
        return groups[0];
    }

    private static ServiceAppointment createServiceAppointment() {
        WorkType workType = HOT_TestDataFactory.createWorkType();
        insert workType;
        HOT_Request__c request = HOT_TestDataFactory.createRequest('TEST', workType);
        insert request;
        WorkOrder workOrder = HOT_TestDataFactory.createWorkOrder(request, workType);
        insert workOrder;
        WorkOrderLineItem workOrderLineItem = HOT_TestDataFactory.createWorkOrderLineItem(workOrder, workType);
        insert workOrderLineItem;
        ServiceAppointment serviceAppointment = HOT_TestDataFactory.createServiceAppointment(workOrderLineItem);
        serviceAppointment.HOT_Request__c = request.Id;
        insert serviceAppointment;
        return serviceAppointment;
    }
}
