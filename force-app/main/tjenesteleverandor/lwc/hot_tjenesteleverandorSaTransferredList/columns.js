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
        label: 'Informasjon',
        name: 'HOT_Information__c',
        type: 'String'
    },
    {
        label: 'Tema',
        name: 'HOT_FreelanceSubject__c',
        type: 'String'
    },
    {
        label: 'Tolkemetode',
        name: 'HOT_WorkTypeName__c',
        type: 'String'
    },
    {
        label: 'Region',
        name: 'HOT_ServiceTerritoryName__c',
        type: 'String'
    },
    {
        label: 'Bekreftelsesfrist',
        name: 'HOT_TjenesteleverandorDeadline__c',
        type: 'Datetime'
    }
];

export let inDetailsColumns = [
    {
        label: 'Tid',
        name: 'StartAndEndDate',
        type: 'Datetime'
    },
    {
        label: 'Informasjon',
        name: 'HOT_Information__c',
        type: 'String'
    },
    {
        label: 'Tema',
        name: 'HOT_FreelanceSubject__c',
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
        label: 'Info',
        name: 'HOT_Information__c',
        type: 'String'
    },
    {
        label: 'Tema',
        name: 'HOT_FreelanceSubject__c',
        type: 'String'
    },
    {
        label: 'Tolkemetode',
        name: 'HOT_WorkTypeName__c',
        type: 'String'
    },
    {
        label: 'Region',
        name: 'HOT_ServiceTerritoryName__c',
        type: 'String'
    },
    {
        label: 'Bekreftelsesfrist',
        name: 'HOT_TjenesteleverandorDeadline__c',
        type: 'Datetime'
    }
];
