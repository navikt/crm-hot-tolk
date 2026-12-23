export const serviceAppointmentColumns = [
    { name: 'AppointmentNumber', label: 'Oppdragsnummer' },
    { name: 'earliestStartPermitted', label: 'Bestilt starttid' },
    { name: 'dueDate', label: 'Bestilt slutttid' },
    { name: 'Status', label: 'Status' },
    { name: 'Subject', label: 'Tema' }
];

export const wageClaimColumns = [
    { name: 'Name', label: 'Lønnskrav' },
    { name: 'ServiceAppointmentName__c', label: 'Oppdrag' },
    { name: 'startTime', label: 'Starttid' },
    { name: 'endTime', label: 'Slutttid' },
    { name: 'Reason__c', label: 'Årsak' },
    { name: 'AssignmentType__c', label: 'Oppdragstype' },
    { name: 'WorkTypeName__c', label: 'Arbeidstype' }
];

export const interestedResourceColumns = [
    { name: 'Name', label: 'Interessert ressurs' },
    { name: 'AppointmentNumber__c', label: 'Oppdrag' },
    { name: 'Status__c', label: 'Status' },
    { name: 'Comments__c', label: 'Kommentar' }
];

export const historicalAssignmentColumns = [
    { name: 'Name', label: 'Historisk tildelt ressurs' },
    { name: 'appointmentNumber', label: 'Oppdrag' },
    { name: 'Status__c', label: 'Status' },
    { name: 'scheduledStart', label: 'Planlagt start' },
    { name: 'scheduledEnd', label: 'Planlagt slutt' },
    { name: 'canceledDate', label: 'Avlyst dato' },
    { name: 'StatusComment__c', label: 'Kommentar' }
];

export const absenceColumns = [
    { name: 'AbsenceNumber', label: 'Fraværsnummer' },
    { name: 'startTime', label: 'Starttid' },
    { name: 'endTime', label: 'Slutttid' },
    { name: 'Type', label: 'Type' }
];
