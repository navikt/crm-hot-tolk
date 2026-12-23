import { LightningElement, api, wire } from 'lwc';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { getRecord } from 'lightning/uiRecordApi';

const OBJECT = 'ServiceAppointment';
const APPOINTMENT_NUMBER = `${OBJECT}.AppointmentNumber`;
const OPTIONAL_FIELDS = [
    `${OBJECT}.Status`,
    `${OBJECT}.WorkTypeId`,
    `${OBJECT}.WorkType.Name`,
    `${OBJECT}.HOT_IsScreenInterpreterNew__c`,
    `${OBJECT}.EarliestStartTime`,
    `${OBJECT}.DueDate`,
    `${OBJECT}.HOT_IsReleasedToTjenesteleverandor__c`
];

export default class HotTindServiceAppointmentHighlightPanel extends LightningElement {
    @api recordId;

    @wire(getRecord, { recordId: '$recordId', fields: [APPOINTMENT_NUMBER], optionalFields: OPTIONAL_FIELDS })
    appointment;

    @wire(getObjectInfo, { objectApiName: OBJECT })
    objectInfo;

    get hasLoadError() {
        return Boolean(this.appointment?.error || this.objectInfo?.error);
    }

    get isLoading() {
        return !this.appointment?.data || !this.objectInfo?.data;
    }
}
