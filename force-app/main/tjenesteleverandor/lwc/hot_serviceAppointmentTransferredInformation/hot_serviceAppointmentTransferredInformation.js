import { LightningElement, api, wire } from 'lwc';
import { getFieldValue, getRecord } from 'lightning/uiRecordApi';

const PROVIDER_STATUS = 'ServiceAppointment.HOT_TjenesteleverandorStatus__c';
const TRANSFERRED_WARNING = {
    title: 'Oppdraget er overført til leverandør',
    description:
        'Du skal ikke gjøre større endringer på oppdraget med mindre dette er avtalt med leverandør!\n' +
        'Leverandør vil få varsel når en endring har blitt gjort, og kan se dette i en endringslogg.'
};
const PREVIOUSLY_TRANSFERRED_TITLE = 'Oppdraget har tidligere vært overført til leverandør';

const WARNINGS_BY_STATUS = {
    Transferred: TRANSFERRED_WARNING,
    Accepted: TRANSFERRED_WARNING,
    Expired: {
        title: PREVIOUSLY_TRANSFERRED_TITLE,
        description: 'Akseptfristen har utgått'
    },
    'Cannot Complete': {
        title: PREVIOUSLY_TRANSFERRED_TITLE,
        description: 'Leverandør har satt oppdraget som udekket'
    }
};

export default class HotServiceAppointmentTransferredInformation extends LightningElement {
    @api recordId;

    @wire(getRecord, { recordId: '$recordId', fields: [PROVIDER_STATUS] })
    appointment;

    get warning() {
        return WARNINGS_BY_STATUS[getFieldValue(this.appointment?.data, PROVIDER_STATUS)];
    }

    get hasStatusError() {
        return Boolean(this.appointment?.error);
    }
}
