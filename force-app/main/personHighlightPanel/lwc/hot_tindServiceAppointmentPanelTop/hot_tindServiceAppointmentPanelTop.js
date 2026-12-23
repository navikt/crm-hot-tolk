import { LightningElement, api } from 'lwc';
import { getFieldDisplayValue, getFieldValue } from 'lightning/uiRecordApi';
import timeZone from '@salesforce/i18n/timeZone';

const dateFormat = new Intl.DateTimeFormat('no-NO', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone });
const timeFormat = new Intl.DateTimeFormat('no-NO', { hour: '2-digit', minute: '2-digit', hourCycle: 'h23', timeZone });

export default class HotTindServiceAppointmentPanelTop extends LightningElement {
    @api appointment;

    get appointmentNumber() {
        return getFieldValue(this.appointment, 'ServiceAppointment.AppointmentNumber');
    }

    get formattedAppointmentInfo() {
        const record = this.appointment;

        return [
            getFieldDisplayValue(record, 'ServiceAppointment.Status') ??
                getFieldValue(record, 'ServiceAppointment.Status'),
            getFieldDisplayValue(record, 'ServiceAppointment.WorkTypeId') ??
                getFieldValue(record, 'ServiceAppointment.WorkType.Name'),
            getFieldValue(record, 'ServiceAppointment.HOT_IsScreenInterpreterNew__c') === true ? 'Skjermtolk' : null,
            formatTimeRange(
                getFieldValue(record, 'ServiceAppointment.EarliestStartTime'),
                getFieldValue(record, 'ServiceAppointment.DueDate')
            )
        ]
            .filter(Boolean)
            .join(' / ');
    }
}

function formatTimeRange(start, end) {
    if (!start && !end) {
        return null;
    }

    const first = new Date(start ?? end);
    const date = dateFormat.format(first);
    const firstText = `${date}, kl ${timeFormat.format(first)}`;
    if (!start || !end) {
        return firstText;
    }

    const last = new Date(end);
    const endDate = dateFormat.format(last);
    const endTime = timeFormat.format(last);
    return `${firstText} - ${endDate === date ? endTime : `${endDate}, kl ${endTime}`}`;
}
