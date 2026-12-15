import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import interestedResourcesOfServiceAppointment from '@salesforce/apex/HOT_ServiceResourceController.interestedResourcesOfServiceAppointment';
import { refreshApex } from '@salesforce/apex';

export default class Hot_tjenesteleverandorInterestedResources extends LightningElement {
    _recordId;
    @api assignedServiceResourceId;
    @api assignmentStateKnown = false;
    @api actionLabel;
    @api actionsDisabled = false;

    @api
    get recordId() {
        return this._recordId;
    }

    set recordId(value) {
        if (this._recordId !== value) {
            this.userOpen = undefined;
            this.resourcesResult = undefined;
            this.resources = [];
            this.interestedResourcesError = undefined;
        }
        this._recordId = value;
    }

    routeRecordId;
    resources = [];
    resourcesResult;
    interestedResourcesError;
    userOpen;

    renderedCallback() {
        if (this.assignmentStateKnown && this.userOpen === undefined) {
            this.userOpen = !this.assignedServiceResourceId;
        }
    }

    @wire(CurrentPageReference)
    handlePageReference(pageReference) {
        if (!this.recordId && this.routeRecordId !== pageReference?.state?.c__recordId) {
            this.userOpen = undefined;
            this.resourcesResult = undefined;
            this.resources = [];
            this.interestedResourcesError = undefined;
        }
        this.routeRecordId = pageReference?.state?.c__recordId;
    }

    get effectiveRecordId() {
        return this.recordId || this.routeRecordId;
    }

    @wire(interestedResourcesOfServiceAppointment, { saID: '$effectiveRecordId' })
    wiredResources(result) {
        const { data, error } = result;
        if (data) {
            this.resourcesResult = result;
            this.resources = data;
            this.interestedResourcesError = undefined;
        } else if (error) {
            this.resourcesResult = result;
            this.resources = [];
            this.interestedResourcesError = error;
        }
    }

    get interestedResources() {
        return this.resources
            .filter((resource) => resource.ServiceResource__c !== this.assignedServiceResourceId)
            .map((resource) => ({
                ...resource,
                showAction: Boolean(this.actionLabel)
            }));
    }

    get showResources() {
        return this.assignmentStateKnown && this.interestedResources.length > 0;
    }

    get isOpen() {
        return this.userOpen ?? !this.assignedServiceResourceId;
    }

    handleToggle(event) {
        this.userOpen = event.detail.open;
    }

    handleAssignClick(event) {
        this.dispatchEvent(
            new CustomEvent('resourceaction', { detail: event.currentTarget.dataset.serviceResourceId })
        );
    }

    @api
    async refresh() {
        if (this.resourcesResult) {
            await refreshApex(this.resourcesResult);
        }
    }
}
