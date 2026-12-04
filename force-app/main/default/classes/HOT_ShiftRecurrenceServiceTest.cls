@IsTest
private class HOT_ShiftRecurrenceServiceTest {
    private static HOT_ShiftRecurrenceService.Input input() {
        HOT_ShiftRecurrenceService.Input input = new HOT_ShiftRecurrenceService.Input();
        input.shiftRecord = new Shift(
            StartTime = Datetime.newInstance(2027, 3, 22, 9, 0, 0),
            EndTime = Datetime.newInstance(2027, 3, 22, 17, 0, 0),
            ServiceResourceId = '0Hn000000000001',
            ServiceTerritoryId = '0Hh000000000001',
            OwnerId = UserInfo.getUserId(),
            Label = 'Testvakt',
            Status = 'Tentative',
            TimeSlotType = 'Extended',
            IsNonStandard = true,
            HOT_RepeatFrequency__c = 'Weekly',
            HOT_RepeatEndDate__c = Date.newInstance(2027, 4, 5)
        );
        return input;
    }

    @IsTest
    static void noFrequencyBuildsNothing() {
        HOT_ShiftRecurrenceService.Input input = input();
        input.shiftRecord.HOT_RepeatFrequency__c = null;
        HOT_ShiftRecurrenceService.Output result = HOT_ShiftRecurrenceService.buildShifts(
            new List<HOT_ShiftRecurrenceService.Input>{ input }
        )[0];
        System.assertEquals(0, result.count);
        System.assertEquals(0, result.shifts.size());
    }

    @IsTest
    static void buildsIntervalsInBulkWithoutDuplicatingOriginal() {
        List<Integer> intervals = new List<Integer>{ 1, 7, 14, 28 };
        List<String> frequencies = new List<String>{ 'Daily', 'Weekly', 'Biweekly', 'Every4Weeks' };
        List<HOT_ShiftRecurrenceService.Input> inputs = new List<HOT_ShiftRecurrenceService.Input>();
        for (Integer index = 0; index < frequencies.size(); index++) {
            HOT_ShiftRecurrenceService.Input input = input();
            input.shiftRecord.HOT_RepeatFrequency__c = frequencies[index];
            input.shiftRecord.HOT_RepeatEndDate__c = input.shiftRecord.StartTime.date().addDays(intervals[index] * 2);
            inputs.add(input);
        }
        List<HOT_ShiftRecurrenceService.Output> results = HOT_ShiftRecurrenceService.buildShifts(inputs);
        System.assertEquals(4, results.size());
        for (Integer index = 0; index < results.size(); index++) {
            System.assertEquals(2, results[index].count);
            for (Integer occurrence = 0; occurrence < 2; occurrence++) {
                Shift generated = results[index].shifts[occurrence];
                System.assertEquals(
                    Date.newInstance(2027, 3, 22).addDays((occurrence + 1) * intervals[index]),
                    generated.StartTime.date()
                );
                System.assertEquals(Time.newInstance(9, 0, 0, 0), generated.StartTime.time());
                System.assertEquals(Time.newInstance(17, 0, 0, 0), generated.EndTime.time());
                System.assertEquals(inputs[index].shiftRecord.ServiceResourceId, generated.ServiceResourceId);
                System.assertEquals(inputs[index].shiftRecord.ServiceTerritoryId, generated.ServiceTerritoryId);
                System.assertEquals(inputs[index].shiftRecord.OwnerId, generated.OwnerId);
                System.assertEquals('Testvakt', generated.Label);
                System.assertEquals('Tentative', generated.Status);
                System.assertEquals('Extended', generated.TimeSlotType);
                System.assertEquals(true, generated.IsNonStandard);
                System.assertEquals(null, generated.HOT_RepeatFrequency__c);
                System.assertEquals(null, generated.HOT_RepeatEndDate__c);
            }
        }
    }

    @IsTest
    static void endDateCanBeBeforeNextOccurrence() {
        HOT_ShiftRecurrenceService.Input input = input();
        input.shiftRecord.HOT_RepeatEndDate__c = input.shiftRecord.StartTime.date().addDays(6);
        HOT_ShiftRecurrenceService.Output result = HOT_ShiftRecurrenceService.buildShifts(
            new List<HOT_ShiftRecurrenceService.Input>{ input }
        )[0];
        System.assertEquals(0, result.count);
        System.assertEquals(0, result.shifts.size());
    }

    @IsTest
    static void preservesOvernightTimesAcrossDaylightSaving() {
        User user = new User(Id = UserInfo.getUserId(), TimeZoneSidKey = 'Europe/Oslo');
        update user;
        System.runAs(user) {
            HOT_ShiftRecurrenceService.Input input = input();
            input.shiftRecord.StartTime = Datetime.newInstance(2027, 3, 27, 22, 0, 0);
            input.shiftRecord.EndTime = Datetime.newInstance(2027, 3, 28, 6, 0, 0);
            input.shiftRecord.HOT_RepeatFrequency__c = 'Daily';
            input.shiftRecord.HOT_RepeatEndDate__c = Date.newInstance(2027, 3, 28);
            List<Shift> generated = HOT_ShiftRecurrenceService.buildShifts(
                    new List<HOT_ShiftRecurrenceService.Input>{ input }
                )[0]
                .shifts;
            System.assertEquals(1, generated.size());
            System.assertEquals(Datetime.newInstance(2027, 3, 28, 22, 0, 0), generated[0].StartTime);
            System.assertEquals(Datetime.newInstance(2027, 3, 29, 6, 0, 0), generated[0].EndTime);
        }
    }

    @IsTest
    static void rejectsInvalidSettingsAndExcessiveTransactionSize() {
        HOT_ShiftRecurrenceService.Input input = input();
        input.shiftRecord.HOT_RepeatEndDate__c = input.shiftRecord.StartTime.date().addDays(-1);
        assertInvalid(input, 'Sluttdato');
        input.shiftRecord.HOT_RepeatEndDate__c = null;
        assertInvalid(input, 'Sluttdato');
        input.shiftRecord.HOT_RepeatEndDate__c = input.shiftRecord.StartTime.date();
        input.shiftRecord.HOT_RepeatFrequency__c = 'Invalid';
        assertInvalid(input, 'gjentakelsesintervall');
        input.shiftRecord.HOT_RepeatFrequency__c = 'Daily';
        input.shiftRecord.HOT_RepeatEndDate__c = input.shiftRecord.StartTime.date()
            .addDays(Limits.getLimitDmlRows() + 1);
        assertInvalid(input, 'For mange');
        input.shiftRecord.EndTime = input.shiftRecord.StartTime;
        assertInvalid(input, 'Sluttid');
        input.shiftRecord = null;
        assertInvalid(input, 'En vakt');
    }

    @IsTest
    static void createsRepeatsOnlyOnInitialSaveAndDoesNotRecurse() {
        OperatingHours hours = HOT_TestDataFactory.createOperatingHours();
        insert hours;
        ServiceTerritory territory = HOT_TestDataFactory.createServiceTerritory(hours);
        insert territory;
        ServiceResource resource = HOT_TestDataFactory.createServiceResource(UserInfo.getUserId());
        insert resource;
        insert HOT_TestDataFactory.createServiceTerritoryMember(resource, territory);
        Shift original = new Shift(
            StartTime = Datetime.newInstance(2027, 3, 22, 9, 0, 0),
            EndTime = Datetime.newInstance(2027, 3, 22, 17, 0, 0),
            ServiceTerritoryId = territory.Id,
            ServiceResourceId = resource.Id,
            Status = 'Published',
            TimeSlotType = 'Normal',
            Label = 'Gjentakende testvakt',
            HOT_RepeatFrequency__c = 'Daily',
            HOT_RepeatEndDate__c = Date.newInstance(2027, 3, 24)
        );
        Test.startTest();
        Shift singleShift = original.clone(false, false, false, false);
        singleShift.Label = 'Enkeltvakt';
        singleShift.HOT_RepeatFrequency__c = null;
        singleShift.HOT_RepeatEndDate__c = null;
        insert singleShift;
        System.assertEquals(1, [SELECT COUNT() FROM Shift WHERE Label = 'Enkeltvakt']);
        original.HOT_RepeatEndDate__c = null;
        Database.SaveResult invalid = Database.insert(original, false);
        System.assertEquals(false, invalid.isSuccess());
        System.assertEquals(StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION, invalid.getErrors()[0].getStatusCode());
        original.HOT_RepeatEndDate__c = Date.newInstance(2027, 3, 24);
        insert original;
        original.HOT_RepeatEndDate__c = Date.newInstance(2027, 3, 30);
        update original;
        Test.stopTest();
        List<Shift> created = [
            SELECT Id, StartTime, HOT_RepeatFrequency__c
            FROM Shift
            WHERE Label = 'Gjentakende testvakt'
            ORDER BY StartTime
        ];
        System.assertEquals(3, created.size());
        System.assertEquals(original.Id, created[0].Id);
        System.assertEquals('Daily', created[0].HOT_RepeatFrequency__c);
        System.assertEquals(null, created[1].HOT_RepeatFrequency__c);
        System.assertEquals(null, created[2].HOT_RepeatFrequency__c);
        System.assertEquals(Date.newInstance(2027, 3, 24), created[2].StartTime.date());
    }

    private static void assertInvalid(HOT_ShiftRecurrenceService.Input input, String message) {
        try {
            HOT_ShiftRecurrenceService.buildShifts(new List<HOT_ShiftRecurrenceService.Input>{ input });
            System.assert(false, 'Expected invalid recurrence to fail');
        } catch (HOT_ShiftRecurrenceService.InvalidRecurrenceException error) {
            System.assert(error.getMessage().contains(message), error.getMessage());
        }
    }
}
