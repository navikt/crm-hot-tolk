public with sharing class HOT_ShiftRecurrenceService {
    public class Input {
        @InvocableVariable(required=true)
        public Shift shiftRecord;
    }

    public class Output {
        @InvocableVariable
        public List<Shift> shifts;
        @InvocableVariable
        public Integer count;
    }

    public class InvalidRecurrenceException extends Exception {
    }

    @InvocableMethod(label='Klargjør gjentakende vakter')
    public static List<Output> buildShifts(List<Input> inputs) {
        Map<String, Integer> intervals = new Map<String, Integer>{
            'Daily' => 1,
            'Weekly' => 7,
            'Biweekly' => 14,
            'Every4Weeks' => 28
        };
        Integer remainingRows = Limits.getLimitDmlRows() - Limits.getDmlRows();
        Integer plannedRows = 0;
        List<Output> outputs = new List<Output>();
        for (Input input : inputs) {
            Shift original = input.shiftRecord;
            if (original == null) {
                throw new InvalidRecurrenceException('En vakt må angis.');
            }
            Output output = new Output();
            output.shifts = new List<Shift>();
            if (String.isNotBlank(original.HOT_RepeatFrequency__c)) {
                if (original.StartTime == null || original.EndTime == null || original.EndTime <= original.StartTime) {
                    throw new InvalidRecurrenceException('Sluttid må være etter starttid.');
                }
                if (!intervals.containsKey(original.HOT_RepeatFrequency__c)) {
                    throw new InvalidRecurrenceException('Velg gjentakelsesintervall.');
                }
                Date firstDate = original.StartTime.date();
                if (original.HOT_RepeatEndDate__c == null || original.HOT_RepeatEndDate__c < firstDate) {
                    throw new InvalidRecurrenceException('Sluttdato må være på eller etter startdato.');
                }
                Integer interval = intervals.get(original.HOT_RepeatFrequency__c);
                List<Integer> offsets = getOccurrenceOffsets(
                    firstDate,
                    original.HOT_RepeatEndDate__c,
                    interval,
                    original.HOT_RepeatDays__c,
                    remainingRows - plannedRows
                );
                plannedRows += offsets.size();
                for (Integer offset : offsets) {
                    output.shifts.add(
                        new Shift(
                            OwnerId = original.OwnerId,
                            Label = original.Label,
                            StartTime = Datetime.newInstance(firstDate.addDays(offset), original.StartTime.time()),
                            EndTime = Datetime.newInstance(
                                original.EndTime.date().addDays(offset),
                                original.EndTime.time()
                            ),
                            ServiceResourceId = original.ServiceResourceId,
                            ServiceTerritoryId = original.ServiceTerritoryId,
                            JobProfileId = original.JobProfileId,
                            Status = original.Status,
                            TimeSlotType = original.TimeSlotType,
                            IsNonStandard = original.IsNonStandard,
                            ShiftTemplateId = original.ShiftTemplateId
                        )
                    );
                }
            }
            output.count = output.shifts.size();
            outputs.add(output);
        }
        return outputs;
    }

    private static List<Integer> getOccurrenceOffsets(
        Date firstDate,
        Date endDate,
        Integer interval,
        String repeatDays,
        Integer availableRows
    ) {
        List<String> dayNames = new List<String>{
            'monday',
            'tuesday',
            'wednesday',
            'thursday',
            'friday',
            'saturday',
            'sunday'
        };
        Set<String> selectedDays;
        if (interval == 1) {
            selectedDays = new Set<String>(dayNames);
        } else {
            if (String.isBlank(repeatDays)) {
                throw new InvalidRecurrenceException('Velg minst én ukedag ved ukentlig gjentakelse.');
            }
            selectedDays = new Set<String>(repeatDays.split(';'));
            if (!new Set<String>(dayNames).containsAll(selectedDays)) {
                throw new InvalidRecurrenceException('Ugyldig gjentakelsesdag.');
            }
        }
        Integer firstWeekday = Math.mod(Math.mod(Date.newInstance(1900, 1, 1).daysBetween(firstDate), 7) + 7, 7);
        Integer days = firstDate.daysBetween(endDate);
        Integer weekInterval = interval == 1 ? 7 : interval;
        List<Integer> offsets = new List<Integer>();
        for (Integer weekOffset = -firstWeekday; weekOffset <= days; weekOffset += weekInterval) {
            for (Integer dayIndex = 0; dayIndex < dayNames.size(); dayIndex++) {
                Integer offset = weekOffset + dayIndex;
                if (offset > 0 && offset <= days && selectedDays.contains(dayNames[dayIndex])) {
                    offsets.add(offset);
                    if (offsets.size() > availableRows) {
                        throw new InvalidRecurrenceException(
                            'For mange vakter i samme lagring. Velg en tidligere sluttdato.'
                        );
                    }
                }
            }
        }
        return offsets;
    }
}
