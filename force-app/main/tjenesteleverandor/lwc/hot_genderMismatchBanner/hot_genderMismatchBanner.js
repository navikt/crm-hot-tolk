import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import RESOURCE_GENDER from '@salesforce/schema/ServiceResource.HOT_InterpreterGender__c';
import USER_ID from '@salesforce/user/Id';

const STATUS = 'ServiceAppointment.Status';
const PREFERRED_GENDER = 'ServiceAppointment.HOT_UserPreferredGender__c';
const SERVICE_RESOURCE = 'ServiceAppointment.HOT_ServiceResource__c';

function logLookupError(objectName, error) {
    const body = Array.isArray(error.body) ? error.body[0] : error.body;
    console.error('hot_genderMismatchBanner getRecord failed', objectName, error.status, body?.errorCode);
}

export default class Hot_genderMismatchBanner extends LightningElement {
    @api recordId;
    @api selectedResourceId;
    @api requestedGender;

    appointment;
    resource;
    dismissed = false;

    get preferredGender() {
        const gender = this.recordId ? getFieldValue(this.appointment, PREFERRED_GENDER) : this.requestedGender;
        return gender?.trim();
    }

    get resourceId() {
        if (!this.preferredGender) return undefined;
        if (!this.recordId) return this.selectedResourceId || undefined;
        if (this.appointment?.id !== this.recordId) return undefined;
        const status = getFieldValue(this.appointment, STATUS);
        if (!['Scheduled', 'Dispatched'].includes(status)) return undefined;
        return getFieldValue(this.appointment, SERVICE_RESOURCE) || undefined;
    }

    get resourceGender() {
        if (!this.resource || this.resource.id !== this.resourceId) return undefined;
        return getFieldValue(this.resource, RESOURCE_GENDER)?.trim();
    }

    get dismissedKey() {
        return `genderMismatchBannerDismissed_${this.recordId}_${USER_ID}_${this.resourceId}_${this.preferredGender}_${this.resourceGender}`;
    }

    get showBanner() {
        return !this.dismissed && !!this.resourceGender && this.preferredGender !== this.resourceGender;
    }

    @wire(getRecord, { recordId: '$recordId', fields: [STATUS, PREFERRED_GENDER, SERVICE_RESOURCE] })
    wiredAppointment({ data, error }) {
        if (!this.recordId || (data && data.id !== this.recordId)) return;
        this.appointment = data;
        if (error) logLookupError('ServiceAppointment', error);
        this.restoreDismissal();
    }

    @wire(getRecord, { recordId: '$resourceId', fields: [RESOURCE_GENDER] })
    wiredResource({ data, error }) {
        if (data && data.id !== this.resourceId) return;
        this.resource = data;
        if (error) logLookupError('ServiceResource', error);
        this.restoreDismissal();
    }

    restoreDismissal() {
        this.dismissed = false;
        if (!this.recordId || !this.showBanner) return;

        try {
            this.dismissed = window.localStorage.getItem(this.dismissedKey) === '1';
        } catch (error) {
            console.error('hot_genderMismatchBanner could not read dismissal', error);
        }
    }

    handleClose() {
        this.dismissed = true;
        if (!this.recordId) return;
        try {
            window.localStorage.setItem(this.dismissedKey, '1');
        } catch (error) {
            console.error('hot_genderMismatchBanner could not remember dismissal', error);
        }
    }
}
