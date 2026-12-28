import { LightningElement, api, wire } from 'lwc';
import { getFieldValue, getRecord } from 'lightning/uiRecordApi';

const PROVIDER_STATUS = 'ServiceAppointment.HOT_TjenesteleverandorStatus__c';
const TRANSFERRED_WARNING = {
    title: 'Oppdraget er overført til leverandør',
    type: 'warning',
    description:
        'Du skal ikke gjøre større endringer på oppdraget med mindre dette er avtalt med leverandør!\n' +
        'Leverandør vil få varsel når en endring har blitt gjort, og kan se dette i en endringslogg.'
};
const PREVIOUSLY_TRANSFERRED_TITLE = 'Oppdraget har tidligere vært overført til leverandør';

const BANNERS_BY_STATUS = {
    Transferred: TRANSFERRED_WARNING,
    Accepted: TRANSFERRED_WARNING,
    Expired: {
        title: PREVIOUSLY_TRANSFERRED_TITLE,
        description: 'Akseptsfristen har utgått.',
        type: 'info'
    },
    'Cannot Complete': {
        title: PREVIOUSLY_TRANSFERRED_TITLE,
        description: 'Leverandør satt oppdraget til Udekket',
        type: 'info'
    }
};

export default class HotServiceAppointmentTransferredInformation extends LightningElement {
    @api recordId;

    @wire(getRecord, { recordId: '$recordId', fields: [PROVIDER_STATUS] })
    appointment;

    get providerStatus() {
        return getFieldValue(this.appointment?.data, PROVIDER_STATUS);
    }

    get showCard() {
        return Boolean(this.recordId && (this.providerStatus || this.hasStatusError));
    }

    get banner() {
        return BANNERS_BY_STATUS[this.providerStatus];
    }

    get cardClass() {
        return this.banner?.type === 'info'
            ? 'slds-card slds-p-around_small transfer-card transfer-card_info'
            : 'slds-card slds-p-around_small transfer-card';
    }

    get hasStatusError() {
        return Boolean(this.appointment?.error);
    }
}
