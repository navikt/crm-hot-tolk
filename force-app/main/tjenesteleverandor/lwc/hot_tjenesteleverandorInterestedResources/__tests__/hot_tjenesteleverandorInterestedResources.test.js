import { createElement } from 'lwc';
import InterestedResources from 'c/hot_tjenesteleverandorInterestedResources';
import getResources from '@salesforce/apex/HOT_ServiceResourceController.interestedResourcesOfServiceAppointment';
import { refreshApex } from '@salesforce/apex';

jest.mock('c/hot_sharedFonts', () => ({ __esModule: true, default: [] }), { virtual: true });
jest.mock(
    'c/hot_expansionCard',
    () => require('../../../../../test/jest-mocks/c/hot_expansionCard/hot_expansionCard'),
    { virtual: true }
);
jest.mock('c/hot_tag', () => require('../../../../../test/jest-mocks/c/hot_tag/hot_tag'), { virtual: true });
jest.mock('c/hot_button', () => require('../../../../../test/jest-mocks/c/button/button'), { virtual: true });

jest.mock(
    '@salesforce/apex/HOT_ServiceResourceController.interestedResourcesOfServiceAppointment',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const resources = [
    { Id: 'i1', ServiceResource__c: 'r1', ServiceResource__r: { Name: 'One' }, Status__c: 'Interested' },
    { Id: 'i2', ServiceResource__c: 'r2', ServiceResource__r: { Name: 'Two' }, Status__c: 'Interested' },
    { Id: 'i3', ServiceResource__c: 'r3', ServiceResource__r: { Name: 'Three' }, Status__c: 'Declined' }
];
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function createComponent() {
    const element = createElement('c-hot-tjenesteleverandor-interested-resources', { is: InterestedResources });
    element.recordId = 'sa1';
    document.body.appendChild(element);
    return element;
}

describe('interested resources', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('waits for assignment state, filters the current resource, and preserves a manual toggle', async () => {
        const element = createComponent();
        getResources.emit(resources);
        await flush();
        expect(element.shadowRoot.querySelector('c-hot_expansion-card')).toBeNull();

        element.assignedServiceResourceId = 'r1';
        element.actionLabel = 'Endre tolk';
        element.assignmentStateKnown = true;
        await flush();
        const card = element.shadowRoot.querySelector('c-hot_expansion-card');
        expect(card.open).toBe(false);
        expect(element.shadowRoot.querySelectorAll('li')).toHaveLength(2);
        expect(element.shadowRoot.textContent).not.toContain('One');
        expect(element.shadowRoot.querySelector('c-hot_tag').textContent).toBe('2');
        expect(element.shadowRoot.querySelectorAll('c-hot_button')).toHaveLength(2);

        card.dispatchEvent(new CustomEvent('toggle', { detail: { open: true } }));
        element.assignedServiceResourceId = 'r2';
        await flush();
        expect(card.open).toBe(true);
        expect(element.shadowRoot.textContent).toContain('One');
        expect(element.shadowRoot.textContent).not.toContain('Two');
    });

    it('opens by default without an assignment and emits the chosen resource', async () => {
        const element = createComponent();
        element.assignmentStateKnown = true;
        element.actionLabel = 'Tildel';
        const handler = jest.fn();
        element.addEventListener('resourceaction', handler);
        getResources.emit(resources);
        await flush();
        expect(element.shadowRoot.querySelector('c-hot_expansion-card').open).toBe(true);
        element.shadowRoot.querySelector('c-hot_button').dispatchEvent(new CustomEvent('buttonclick'));
        expect(handler.mock.calls[0][0].detail).toBe('r1');
        await element.refresh();
        expect(refreshApex).toHaveBeenCalledTimes(1);
    });

    it.each(['Tildel', 'Endre tolk'])('offers %s for resources regardless of status', async (actionLabel) => {
        const element = createComponent();
        element.assignmentStateKnown = true;
        element.actionLabel = actionLabel;
        const handler = jest.fn();
        element.addEventListener('resourceaction', handler);
        getResources.emit(resources);
        await flush();

        const buttons = element.shadowRoot.querySelectorAll('c-hot_button');
        expect(buttons).toHaveLength(3);
        expect(buttons[2].buttonLabel).toBe(actionLabel);
        buttons[2].dispatchEvent(new CustomEvent('buttonclick'));
        expect(handler.mock.calls[0][0].detail).toBe('r3');
    });

    it('retains the initial state on refresh and resets it for a different appointment', async () => {
        const element = createComponent();
        element.assignmentStateKnown = true;
        getResources.emit(resources);
        await flush();
        expect(element.shadowRoot.querySelector('c-hot_expansion-card').open).toBe(true);
        element.assignedServiceResourceId = 'r1';
        await flush();
        expect(element.shadowRoot.querySelector('c-hot_expansion-card').open).toBe(true);
        element.recordId = 'sa2';
        getResources.emit(resources);
        await flush();
        expect(element.shadowRoot.querySelector('c-hot_expansion-card').open).toBe(false);
    });

    it('hides an empty filtered list and reports loading errors', async () => {
        const element = createComponent();
        element.assignmentStateKnown = true;
        element.assignedServiceResourceId = 'r1';
        getResources.emit([resources[0]]);
        await flush();
        expect(element.shadowRoot.querySelector('c-hot_expansion-card')).toBeNull();
        getResources.error();
        await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Kunne ikke hente');
    });
});
