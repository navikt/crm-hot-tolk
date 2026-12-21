import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import { gql, graphql } from 'lightning/graphql';
import USER_ID from '@salesforce/user/Id';

const STATUS = 'ServiceAppointment.Status';
const PREFERRED_GENDER = 'ServiceAppointment.HOT_UserPreferredGender__c';
const SERVICE_RESOURCE = 'ServiceAppointment.HOT_ServiceResource__c';

// Dispatchers can read the interpreter and person, but not the intervening Account record.
const INTERPRETER_QUERY = gql`
    query InterpreterGender($resourceId: ID!) {
        uiapi {
            query {
                ServiceResource(where: { Id: { eq: $resourceId } }, first: 1) {
                    edges {
                        node {
                            Id
                        }
                    }
                }
                Person__c(
                    where: {
                        CRM_Account__c: { inq: { ServiceResource: { Id: { eq: $resourceId } }, ApiName: "AccountId" } }
                    }
                    first: 2
                ) {
                    edges {
                        node {
                            Id
                            INT_Sex__c {
                                value
                            }
                        }
                    }
                }
            }
        }
    }
`;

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

    get resourceVariables() {
        return this.resourceId ? { resourceId: this.resourceId } : undefined;
    }

    get resourceGender() {
        return this.resource?.id === this.resourceId ? this.resource?.gender : undefined;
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
        if (error) {
            const body = Array.isArray(error.body) ? error.body[0] : error.body;
            console.error('hot_genderMismatchBanner appointment lookup failed', error.status, body?.errorCode);
        }
        this.restoreDismissal();
    }

    @wire(graphql, { query: INTERPRETER_QUERY, variables: '$resourceVariables' })
    wiredResource({ data, errors }) {
        const records = data?.uiapi?.query;
        const id = records?.ServiceResource?.edges[0]?.node.Id;
        if (id && id !== this.resourceId) return;
        const people = records?.Person__c?.edges;
        this.resource = undefined;
        if (errors?.length) {
            console.error('hot_genderMismatchBanner interpreter lookup failed', errors[0].extensions?.errorCode);
        } else if (id && people?.length === 1) {
            this.resource = { id, gender: people[0].node.INT_Sex__c?.value?.trim() };
        }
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
