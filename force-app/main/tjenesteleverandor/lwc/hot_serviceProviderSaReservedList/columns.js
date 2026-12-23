export let columns = [
    {
        label: 'Oppdragsnummer',
        name: 'AppointmentNumber',
        type: 'String'
    },    
    {
        label: 'Tid',
        name: 'StartAndEndDate',
        type: 'Datetime'
    },
    {
        label: 'Tolkemetode',
        name: 'HOT_WorkTypeName__c',
        type: 'String'
    },
    {
        label: 'Tema',
        name: 'HOT_FreelanceSubject__c',
        type: 'String'
    },
    {
        label: 'Status',
        name: 'Status',
        type: 'String'
    },
    {
        label: 'Region',
        name: 'HOT_ServiceTerritoryName__c',
        type: 'String'
    }
];

export let mobileColumns = [
    {
        label: 'Tid',
        name: 'startAndEndDateWeekday',
        type: 'String',
        bold: true
    },
    {
        label: 'Tolkemetode',
        name: 'HOT_WorkTypeName__c',
        type: 'String'
    },
    {
        label: 'Tema',
        name: 'HOT_FreelanceSubject__c',
        type: 'String'
    },
    {
        label: 'Status',
        name: 'Status',
        type: 'String'
    },
    {
        label: 'Region',
        name: 'HOT_ServiceTerritoryName__c',
        type: 'String'
    }
];
