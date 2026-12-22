import { createElement } from 'lwc';
import WantedResourceSearch from 'c/hot_flowWantedResourceSearch';
import getResources from '@salesforce/apex/HOT_ServiceResourceController.getAllServiceResources';
import getResourceDetails from '@salesforce/apex/HOT_ServiceResourceController.getResourceDetails';

jest.mock('c/hot_sharedFonts', () => ({ __esModule: true, default: [] }), { virtual: true });
jest.mock('c/hot_tag', () => require('../../../../../test/jest-mocks/c/hot_tag/hot_tag'), { virtual: true });
jest.mock('lightning/flowSupport', () => ({
    FlowAttributeChangeEvent: class extends CustomEvent {
        constructor(attributeName, attributeValue) {
            super('lightning__flowattributechange');
            this.attributeName = attributeName;
            this.attributeValue = attributeValue;
        }
    }
}));

jest.mock(
    '@salesforce/apex/HOT_ServiceResourceController.getAllServiceResources',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/HOT_ServiceResourceController.getResourceDetails', () => ({ default: jest.fn() }), {
    virtual: true
});

const resources = [
    { Id: 'r1', Name: 'Alice' },
    { Id: 'r2', Name: 'Bob' }
];
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function createComponent(initialId) {
    const element = createElement('c-hot-flow-wanted-resource-search', { is: WantedResourceSearch });
    element.recordId = 'sa1';
    element.initialServiceResourceId = initialId;
    document.body.appendChild(element);
    return element;
}

describe('resource search preselection', () => {
    beforeEach(() => {
        getResourceDetails.mockImplementation(({ resourceId }) =>
            Promise.resolve({ id: resourceId, name: resources.find((resource) => resource.Id === resourceId).Name })
        );
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('resolves an initial resource and publishes it to Flow', async () => {
        const element = createComponent('r1');
        const handler = jest.fn();
        element.addEventListener('lightning__flowattributechange', handler);
        getResources.emit(resources);
        await flush();
        expect(element.shadowRoot.querySelector('input').value).toBe('Alice');
        expect(element.shadowRoot.querySelector('.resource-name').textContent).toBe('Alice');
        expect(handler).toHaveBeenCalledWith(expect.objectContaining({ attributeName: 'value', attributeValue: 'r1' }));
        expect(getResourceDetails).toHaveBeenCalledWith({ resourceId: 'r1', serviceAppointmentId: 'sa1' });
    });

    it('accepts a late initial input and rejects an excluded or unavailable resource', async () => {
        const element = createComponent();
        element.excludedServiceResourceId = 'r1';
        getResources.emit(resources);
        await flush();
        element.initialServiceResourceId = 'r1';
        await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('ikke tilgjengelig');
        expect(element.value).toBe('');
        expect(getResourceDetails).not.toHaveBeenCalled();
    });

    it('does not restore a pending preselection after the user types', async () => {
        let resolveDetails;
        getResourceDetails.mockReturnValue(new Promise((resolve) => (resolveDetails = resolve)));
        const element = createComponent('r1');
        getResources.emit(resources);
        await flush();
        const input = element.shadowRoot.querySelector('input');
        input.value = 'Bob';
        input.dispatchEvent(new CustomEvent('input'));
        resolveDetails({ id: 'r1', name: 'Alice' });
        await flush();
        expect(element.value).toBe('');
        expect(input.value).toBe('Bob');
        expect(element.shadowRoot.querySelector('.resource-name')).toBeNull();
    });

    it('allows the user to replace a preselected resource', async () => {
        const element = createComponent('r1');
        getResources.emit(resources);
        await flush();
        const input = element.shadowRoot.querySelector('input');
        input.value = 'Bob';
        input.dispatchEvent(new CustomEvent('input'));
        await flush();
        element.shadowRoot.querySelector('.search-result').click();
        await flush();
        expect(element.value).toBe('r2');
        expect(element.shadowRoot.querySelector('.resource-name').textContent).toBe('Bob');
    });

    it('reports a details failure without publishing a preselection', async () => {
        getResourceDetails.mockRejectedValue(new Error('unavailable'));
        const element = createComponent('r1');
        const handler = jest.fn();
        element.addEventListener('lightning__flowattributechange', handler);
        getResources.emit(resources);
        await flush();
        expect(element.value).toBe('');
        expect(handler).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Kunne ikke hente');
    });

    it('does not publish an old pending preselection when the input changes', async () => {
        let resolveDetails;
        getResourceDetails.mockReturnValue(new Promise((resolve) => (resolveDetails = resolve)));
        const element = createComponent('r1');
        getResources.emit(resources);
        await flush();
        element.initialServiceResourceId = 'missing';
        resolveDetails({ id: 'r1', name: 'Alice' });
        await flush();
        expect(element.value).toBe('');
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('ikke tilgjengelig');
    });
});
