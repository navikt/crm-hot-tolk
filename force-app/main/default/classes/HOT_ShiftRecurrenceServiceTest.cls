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
            ShiftTemplateId = '0iJ000000000001',
            HOT_RepeatFrequency__c = 'Weekly',
            HOT_RepeatDays__c = 'monday',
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
                System.assertEquals(inputs[index].shiftRecord.ShiftTemplateId, generated.ShiftTemplateId);
                System.assertEquals(null, generated.HOT_RepeatDays__c);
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
    static void buildsSelectedDaysInCalendarWeeksForWeeklyIntervals() {
        List<String> frequencies = new List<String>{ 'Weekly', 'Biweekly', 'Every4Weeks' };
        List<List<String>> expectedDates = new List<List<String>>{
            new List<String>{ '2027-03-25', '2027-03-28', '2027-03-30', '2027-04-01', '2027-04-04' },
            new List<String>{ '2027-03-25', '2027-03-28', '2027-04-06', '2027-04-08', '2027-04-11' },
            new List<String>{ '2027-03-25', '2027-03-28', '2027-04-20', '2027-04-22', '2027-04-25' }
        };
        List<HOT_ShiftRecurrenceService.Input> inputs = new List<HOT_ShiftRecurrenceService.Input>();
        for (Integer index = 0; index < frequencies.size(); index++) {
            HOT_ShiftRecurrenceService.Input input = input();
            input.shiftRecord.StartTime = Datetime.newInstance(2027, 3, 24, 9, 0, 0);
            input.shiftRecord.EndTime = Datetime.newInstance(2027, 3, 24, 17, 0, 0);
            input.shiftRecord.HOT_RepeatFrequency__c = frequencies[index];
            input.shiftRecord.HOT_RepeatDays__c = 'tuesday;thursday;sunday';
            input.shiftRecord.HOT_RepeatEndDate__c = Date.valueOf(expectedDates[index][4]);
            inputs.add(input);
        }
        List<HOT_ShiftRecurrenceService.Output> results = HOT_ShiftRecurrenceService.buildShifts(inputs);
        for (Integer index = 0; index < results.size(); index++) {
            System.assertEquals(5, results[index].count);
            for (Integer occurrence = 0; occurrence < results[index].count; occurrence++) {
                Shift generated = results[index].shifts[occurrence];
                System.assertEquals(Date.valueOf(expectedDates[index][occurrence]), generated.StartTime.date());
                System.assertEquals(inputs[index].shiftRecord.ShiftTemplateId, generated.ShiftTemplateId);
                System.assertEquals(null, generated.HOT_RepeatFrequency__c);
                System.assertEquals(null, generated.HOT_RepeatDays__c);
            }
        }
    }

    @IsTest
    static void supportsAllSevenWeekdaysWithoutDuplicatingOriginal() {
        HOT_ShiftRecurrenceService.Input input = input();
        input.shiftRecord.HOT_RepeatDays__c = 'monday;tuesday;wednesday;thursday;friday;saturday;sunday';
        input.shiftRecord.HOT_RepeatEndDate__c = Date.newInstance(2027, 3, 29);
        List<Shift> generated = HOT_ShiftRecurrenceService.buildShifts(
                new List<HOT_ShiftRecurrenceService.Input>{ input }
            )[0]
            .shifts;
        System.assertEquals(7, generated.size());
        for (Integer index = 0; index < generated.size(); index++) {
            System.assertEquals(Date.newInstance(2027, 3, 23).addDays(index), generated[index].StartTime.date());
        }
    }

    @IsTest
    static void preservesOvernightTimesAcrossDaylightSaving() {
        User user = new User(Id = UserInfo.getUserId(), TimeZoneSidKey = 'Europe/Oslo');
        update user;
        System.runAs(user) {
            HOT_ShiftRecurrenceService.Input input = input();
            input.shiftRecord.StartTime = Datetime.newInstance(2027, 3, 27, 22, 0, 0);
            input.shiftRecord.EndTime = Datetime.newInstance(2027, 3, 28, 6, 0, 0);
            input.shiftRecord.HOT_RepeatDays__c = 'sunday';
            input.shiftRecord.HOT_RepeatEndDate__c = Date.newInstance(2027, 3, 28);
            for (String frequency : new List<String>{ 'Daily', 'Weekly' }) {
                input.shiftRecord.HOT_RepeatFrequency__c = frequency;
                List<Shift> generated = HOT_ShiftRecurrenceService.buildShifts(
                        new List<HOT_ShiftRecurrenceService.Input>{ input }
                    )[0]
                    .shifts;
                System.assertEquals(1, generated.size());
                System.assertEquals(Datetime.newInstance(2027, 3, 28, 22, 0, 0), generated[0].StartTime);
                System.assertEquals(Datetime.newInstance(2027, 3, 29, 6, 0, 0), generated[0].EndTime);
            }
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
        input.shiftRecord.HOT_RepeatFrequency__c = 'Weekly';
        input.shiftRecord.HOT_RepeatDays__c = null;
        assertInvalid(input, 'ukedag');
        input.shiftRecord.HOT_RepeatDays__c = 'invalid';
        assertInvalid(input, 'gjentakelsesdag');
        input.shiftRecord.HOT_RepeatFrequency__c = 'Daily';
        input.shiftRecord.HOT_RepeatEndDate__c = input.shiftRecord.StartTime.date()
            .addDays(Limits.getLimitDmlRows() + 1);
        assertInvalid(input, 'For mange');
        input.shiftRecord.HOT_RepeatFrequency__c = 'Every4Weeks';
        input.shiftRecord.HOT_RepeatDays__c = 'monday;tuesday;wednesday;thursday;friday;saturday;sunday';
        input.shiftRecord.HOT_RepeatEndDate__c = input.shiftRecord.StartTime.date()
            .addDays(Limits.getLimitDmlRows() * 4 + 28);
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
        singleShift.EndTime = singleShift.EndTime.addDays(1);
        insert singleShift;
        System.assertEquals(1, [SELECT COUNT() FROM Shift WHERE Label = 'Enkeltvakt']);
        for (Integer durationHours : new List<Integer>{ 8, 24 }) {
            Shift overnightShift = original.clone(false, false, false, false);
            overnightShift.Label = 'Nattevakt ' + durationHours;
            overnightShift.StartTime = Datetime.newInstance(2027, 3, 22, 22, 0, 0);
            overnightShift.EndTime = overnightShift.StartTime.addHours(durationHours);
            insert overnightShift;
        }
        Shift multiDayShift = original.clone(false, false, false, false);
        multiDayShift.EndTime = multiDayShift.StartTime.addHours(24).addSeconds(1);
        for (String frequency : new List<String>{ 'Daily', 'Weekly', 'Biweekly', 'Every4Weeks' }) {
            multiDayShift.HOT_RepeatFrequency__c = frequency;
            multiDayShift.HOT_RepeatDays__c = frequency == 'Daily' ? null : 'monday';
            Database.SaveResult excessiveDuration = Database.insert(multiDayShift, false);
            System.assertEquals(false, excessiveDuration.isSuccess());
            System.assertEquals(
                StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION,
                excessiveDuration.getErrors()[0].getStatusCode()
            );
            System.assert(excessiveDuration.getErrors()[0].getMessage().contains('24 timer'));
            System.assertEquals(new List<String>{ 'EndTime' }, excessiveDuration.getErrors()[0].getFields());
        }
        original.HOT_RepeatEndDate__c = null;
        Database.SaveResult invalid = Database.insert(original, false);
        System.assertEquals(false, invalid.isSuccess());
        System.assertEquals(StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION, invalid.getErrors()[0].getStatusCode());
        System.assertEquals(new List<String>{ 'HOT_RepeatEndDate__c' }, invalid.getErrors()[0].getFields());
        original.HOT_RepeatEndDate__c = Date.newInstance(2027, 3, 24);
        Shift invalidEndDateShift = original.clone(false, false, false, false);
        invalidEndDateShift.HOT_RepeatEndDate__c = invalidEndDateShift.StartTime.date().addDays(-1);
        Database.SaveResult invalidEndDate = Database.insert(invalidEndDateShift, false);
        System.assertEquals(false, invalidEndDate.isSuccess());
        System.assertEquals(
            StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION,
            invalidEndDate.getErrors()[0].getStatusCode()
        );
        System.assertEquals(
            'Sluttdato for gjentakelse må være etter startdato for vakten.',
            invalidEndDate.getErrors()[0].getMessage()
        );
        System.assertEquals(new List<String>{ 'HOT_RepeatEndDate__c' }, invalidEndDate.getErrors()[0].getFields());
        Shift sameDateShift = original.clone(false, false, false, false);
        sameDateShift.Label = 'Sluttdato lik startdato';
        sameDateShift.HOT_RepeatEndDate__c = sameDateShift.StartTime.date();
        insert sameDateShift;
        System.assertEquals(1, [SELECT COUNT() FROM Shift WHERE Label = 'Sluttdato lik startdato']);
        for (String frequency : new List<String>{ 'Weekly', 'Biweekly', 'Every4Weeks' }) {
            original.HOT_RepeatFrequency__c = frequency;
            Database.SaveResult missingDays = Database.insert(original, false);
            System.assertEquals(false, missingDays.isSuccess());
            System.assertEquals(
                StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION,
                missingDays.getErrors()[0].getStatusCode()
            );
            System.assert(missingDays.getErrors()[0].getMessage().contains('ukedag'));
            System.assertEquals(new List<String>{ 'HOT_RepeatDays__c' }, missingDays.getErrors()[0].getFields());
        }
        original.HOT_RepeatFrequency__c = 'Daily';
        for (String days : new List<String>{ 'monday', 'monday;friday' }) {
            original.HOT_RepeatDays__c = days;
            Database.SaveResult dailyWithDays = Database.insert(original, false);
            System.assertEquals(false, dailyWithDays.isSuccess());
            System.assertEquals(
                StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION,
                dailyWithDays.getErrors()[0].getStatusCode()
            );
            System.assert(dailyWithDays.getErrors()[0].getMessage().contains('Ved Hver dag'));
            System.assertEquals(new List<String>{ 'HOT_RepeatDays__c' }, dailyWithDays.getErrors()[0].getFields());
        }
        original.HOT_RepeatDays__c = null;
        insert original;
        original.HOT_RepeatEndDate__c = Date.newInstance(2027, 3, 30);
        update original;
        Shift weekly = original.clone(false, false, false, false);
        weekly.Label = 'Ukentlig testvakt';
        weekly.HOT_RepeatFrequency__c = 'Biweekly';
        weekly.HOT_RepeatDays__c = 'monday;wednesday;friday';
        weekly.HOT_RepeatEndDate__c = Date.newInstance(2027, 4, 9);
        insert weekly;
        Test.stopTest();
        List<Shift> weeklyCreated = [
            SELECT StartTime, HOT_RepeatFrequency__c, HOT_RepeatDays__c
            FROM Shift
            WHERE Label = 'Ukentlig testvakt'
            ORDER BY StartTime
        ];
        List<String> weeklyDates = new List<String>{
            '2027-03-22',
            '2027-03-24',
            '2027-03-26',
            '2027-04-05',
            '2027-04-07',
            '2027-04-09'
        };
        System.assertEquals(6, weeklyCreated.size());
        for (Integer index = 0; index < weeklyCreated.size(); index++) {
            System.assertEquals(Date.valueOf(weeklyDates[index]), weeklyCreated[index].StartTime.date());
            if (index > 0) {
                System.assertEquals(null, weeklyCreated[index].HOT_RepeatFrequency__c);
                System.assertEquals(null, weeklyCreated[index].HOT_RepeatDays__c);
            }
        }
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
