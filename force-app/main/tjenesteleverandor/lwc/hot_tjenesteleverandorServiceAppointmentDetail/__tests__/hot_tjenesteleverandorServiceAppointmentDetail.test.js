import { createElement } from 'lwc';
import Detail from 'c/hot_tjenesteleverandorServiceAppointmentDetail';
import { getRecord } from 'lightning/uiRecordApi';
import { getRelatedListRecords } from 'lightning/uiRelatedListApi';
import getResources from '@salesforce/apex/HOT_ServiceResourceController.interestedResourcesOfServiceAppointment';
import { refreshApex } from '@salesforce/apex';

jest.mock('c/hot_sharedFonts', () => ({ __esModule: true, default: [] }), { virtual: true });
jest.mock('c/hot_button', () => require('../../../../../test/jest-mocks/c/button/button'), { virtual: true });
jest.mock('c/hot_tag', () => require('../../../../../test/jest-mocks/c/hot_tag/hot_tag'), { virtual: true });
jest.mock(
    'c/hot_expansionCard',
    () => require('../../../../../test/jest-mocks/c/hot_expansionCard/hot_expansionCard'),
    { virtual: true }
);
jest.mock('c/hot_loader', () => require('../../../../../test/jest-mocks/c/hot_resourceTestStub/hot_resourceTestStub'), {
    virtual: true
});
jest.mock(
    'c/hot_localAlert',
    () => require('../../../../../test/jest-mocks/c/hot_resourceTestStub/hot_resourceTestStub'),
    { virtual: true }
);
jest.mock(
    'c/hot_serviceProviderSAHighlightPanel',
    () => require('../../../../../test/jest-mocks/c/hot_resourceTestStub/hot_resourceTestStub'),
    { virtual: true }
);
jest.mock(
    'c/hot_wantedServiceResource',
    () => require('../../../../../test/jest-mocks/c/hot_resourceTestStub/hot_resourceTestStub'),
    { virtual: true }
);
jest.mock(
    'c/hot_tjenesteleverandorSaThreads',
    () => require('../../../../../test/jest-mocks/c/hot_resourceTestStub/hot_resourceTestStub'),
    { virtual: true }
);
jest.mock('lightning/uiRecordApi', () => {
    const actual = jest.requireActual('lightning/uiRecordApi');
    const { createLdsTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
    return { ...actual, getRecord: createLdsTestWireAdapter(jest.fn()) };
});
jest.mock('lightning/uiRelatedListApi', () => {
    const { createLdsTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
    return { getRelatedListRecords: createLdsTestWireAdapter(jest.fn()) };
});
jest.mock(
    '@salesforce/apex/HOT_ServiceResourceController.interestedResourcesOfServiceAppointment',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/HOT_TjenesteleverandorAcceptanceService.acceptServiceAppointments',
    () => ({
        default: jest.fn()
    }),
    { virtual: true }
);

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));
const appointment = (status, message) => ({
    id: 'sa1',
    fields: {
        Status: { value: status },
        HOT_TjenesteleverandorStatus__c: { value: 'Accepted' },
        HOT_MessageToServiceProvider__c: { value: message }
    }
});
const assigned = {
    id: 'ar1',
    fields: {
        ServiceResourceId: { value: 'r1' },
        ServiceResource: { value: { fields: { Name: { value: 'One' } } } }
    }
};

async function createComponent(status, records, message) {
    const element = createElement('c-hot-tjenesteleverandor-service-appointment-detail', { is: Detail });
    element.recordId = 'sa1';
    document.body.appendChild(element);
    getRecord.emit(appointment(status, message));
    getRelatedListRecords.emit({ records });
    await flush();
    getResources.emit([
        { Id: 'i1', ServiceResource__c: 'r1', ServiceResource__r: { Name: 'One' }, Status__c: 'Interested' },
        { Id: 'i2', ServiceResource__c: 'r2', ServiceResource__r: { Name: 'Two' }, Status__c: 'Interested' }
    ]);
    await flush();
    return element;
}

describe('appointment details', () => {
    beforeEach(() => {
        HTMLDialogElement.prototype.showModal = jest.fn(function () {
            this.open = true;
        });
        HTMLDialogElement.prototype.close = jest.fn(function () {
            this.open = false;
        });
        Object.defineProperty(document, 'scrollingElement', { configurable: true, value: document.documentElement });
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows the Nav message immediately above the ordered time', async () => {
        const element = await createComponent('None', [], 'Møt opp i resepsjonen.');
        const message = element.shadowRoot.querySelector('.side-column .message-body');

        expect(message.textContent).toBe('Møt opp i resepsjonen.');
        expect(message.closest('section').nextElementSibling.querySelector('h2').textContent).toBe('Bestilt tid');
    });

    it('opens assignment with the selected resource and clears it for general actions', async () => {
        const element = await createComponent('None', []);
        const list = element.shadowRoot.querySelector('c-hot_tjenesteleverandor-interested-resources');
        expect(element.shadowRoot.querySelectorAll('c-hot_tjenesteleverandor-interested-resources')).toHaveLength(1);
        expect(list.actionLabel).toBe('Tildel');
        expect(element.shadowRoot.querySelectorAll('.resource-actions c-hot_button')).toHaveLength(1);
        list.dispatchEvent(new CustomEvent('resourceaction', { detail: 'r2' }));
        await flush();
        let flow = element.shadowRoot.querySelector('lightning-flow');
        expect(flow.flowApiName).toBe('HOT_SPAssignOrReserveSAService');
        expect(flow.flowInputVariables).toContainEqual({
            name: 'initialServiceResourceId',
            type: 'String',
            value: 'r2'
        });
        element.shadowRoot.querySelector('.close-btn').click();
        await flush();
        element.shadowRoot
            .querySelector('.resource-actions c-hot_button')
            .dispatchEvent(new CustomEvent('buttonclick', { detail: 'assign-or-reserve' }));
        await flush();
        flow = element.shadowRoot.querySelector('lightning-flow');
        expect(flow.flowInputVariables).toEqual([{ name: 'recordId', type: 'String', value: 'sa1' }]);
    });

    it('routes a different interested resource to change, with current assignment context', async () => {
        const element = await createComponent('Dispatched', [assigned]);
        const list = element.shadowRoot.querySelector('c-hot_tjenesteleverandor-interested-resources');
        expect(list.assignedServiceResourceId).toBe('r1');
        expect(list.actionLabel).toBe('Endre tolk');
        expect(element.shadowRoot.querySelectorAll('.resource-actions c-hot_button')).toHaveLength(2);
        list.dispatchEvent(new CustomEvent('resourceaction', { detail: 'r1' }));
        await flush();
        expect(element.shadowRoot.querySelector('lightning-flow')).toBeNull();
        list.dispatchEvent(new CustomEvent('resourceaction', { detail: 'r2' }));
        await flush();
        const flow = element.shadowRoot.querySelector('lightning-flow');
        expect(flow.flowApiName).toBe('HOT_SPChangeInterpreter');
        expect(flow.flowInputVariables).toEqual(
            expect.arrayContaining([
                { name: 'initialServiceResourceId', type: 'String', value: 'r2' },
                { name: 'assignedResourceId', type: 'String', value: 'ar1' },
                { name: 'originalServiceResourceId', type: 'String', value: 'r1' }
            ])
        );
    });

    it('does not allow row actions while assignment data is unavailable', async () => {
        const element = await createComponent('None', []);
        getRelatedListRecords.error();
        await flush();
        const list = element.shadowRoot.querySelector('c-hot_tjenesteleverandor-interested-resources');
        expect(list.assignmentStateKnown).toBe(false);
        expect(list.actionLabel).toBeUndefined();
        expect(element.shadowRoot.querySelector('.resource-actions c-hot_button').disabled).toBe(true);
        list.dispatchEvent(new CustomEvent('resourceaction', { detail: 'r2' }));
        await flush();
        expect(element.shadowRoot.querySelector('lightning-flow')).toBeNull();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Kunne ikke laste');
    });

    it('uses the change Flow for a reserved interpreter', async () => {
        const element = await createComponent('Scheduled', [assigned]);
        const list = element.shadowRoot.querySelector('c-hot_tjenesteleverandor-interested-resources');
        list.dispatchEvent(new CustomEvent('resourceaction', { detail: 'r2' }));
        await flush();
        expect(element.shadowRoot.querySelector('lightning-flow').flowApiName).toBe('HOT_SPChangeInterpreter');
    });

    it('refreshes both the assignment and interested resources after a Flow finishes', async () => {
        const element = await createComponent('None', []);
        const list = element.shadowRoot.querySelector('c-hot_tjenesteleverandor-interested-resources');
        list.dispatchEvent(new CustomEvent('resourceaction', { detail: 'r2' }));
        await flush();
        element.shadowRoot
            .querySelector('lightning-flow')
            .dispatchEvent(new CustomEvent('statuschange', { detail: { status: 'FINISHED' } }));
        await flush();
        expect(refreshApex).toHaveBeenCalledTimes(2);
        expect(element.shadowRoot.querySelector('lightning-flow')).toBeNull();
    });

    it('reports a refresh failure after a Flow finishes', async () => {
        const element = await createComponent('None', []);
        const list = element.shadowRoot.querySelector('c-hot_tjenesteleverandor-interested-resources');
        list.dispatchEvent(new CustomEvent('resourceaction', { detail: 'r2' }));
        await flush();
        refreshApex.mockRejectedValueOnce(new Error('Refresh failed'));
        element.shadowRoot
            .querySelector('lightning-flow')
            .dispatchEvent(new CustomEvent('statuschange', { detail: { status: 'FINISHED' } }));
        await flush();
        expect(element.shadowRoot.querySelector('c-hot_local-alert').title).toBe('Refresh failed');
    });
});
