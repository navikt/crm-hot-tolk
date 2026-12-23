import { LightningElement, api, wire } from 'lwc';
import getServiceAppointmentHistory from '@salesforce/apex/HOT_ServiceAppointmentHistoryController.getServiceAppointmentHistory';
import { formatDatetime } from 'c/datetimeFormatterNorwegianTime';

const COLUMNS = [
    { name: 'date', label: 'Dato' },
    { name: 'user', label: 'Hvem' },
    { name: 'field', label: 'Felt' },
    { name: 'oldValue', label: 'Opprinnelig verdi' },
    { name: 'newValue', label: 'Ny verdi' }
].map((column) => ({ type: 'String', ...column }));

function formatValue(value) {
    if (typeof value === 'boolean') {
        return value ? 'Ja' : 'Nei';
    }
    return value == null ? '—' : String(value);
}

export default class hot_ServiceAppointmentHistory extends LightningElement {
    columns = COLUMNS;
    records;
    error;
    appointmentId;

    @api
    get recordId() {
        return this.appointmentId;
    }

    set recordId(value) {
        const appointmentId = value || undefined;
        if (appointmentId !== this.appointmentId) {
            this.records = undefined;
            this.error = undefined;
            this.appointmentId = appointmentId;
        }
    }

    @wire(getServiceAppointmentHistory, { serviceAppointmentId: '$appointmentId' })
    wiredHistory({ data, error }) {
        this.error = error;
        this.records = data?.map((entry) => ({
            Id: entry.id,
            date: formatDatetime(entry.createdDate),
            field: entry.fieldLabel,
            user: 'Nav',
            oldValue: formatValue(entry.oldValue),
            newValue: formatValue(entry.newValue)
        }));
    }

    get hasRecords() {
        return this.records?.length > 0;
    }
}
