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
    { name: 'AssignmentType__c', label: 'Oppdragstype' },
    { name: 'WorkTypeName__c', label: 'Arbeidstype' }
];

export const interestedResourceColumns = [
    { name: 'Name', label: 'Interessert ressurs' },
    { name: 'AppointmentNumber__c', label: 'Oppdrag' },
    { name: 'Status__c', label: 'Status' },
    { name: 'Comments__c', label: 'Kommentar' }
];
