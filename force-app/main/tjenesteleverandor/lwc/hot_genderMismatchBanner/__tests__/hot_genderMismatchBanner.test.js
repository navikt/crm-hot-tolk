import { createElement } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import { graphql } from 'lightning/graphql';
import HotGenderMismatchBanner from 'c/hot_genderMismatchBanner';

const RECORD_ID = '08p000000000001AAA';
const RESOURCE_ID = '0Hn000000000001AAA';
const flushPromises = () => Promise.resolve();

function appointment(preferredGender, resourceId = RESOURCE_ID, status = 'Scheduled') {
    return {
        apiName: 'ServiceAppointment',
        id: RECORD_ID,
        fields: {
            Status: { value: status },
            HOT_UserPreferredGender__c: { value: preferredGender },
            HOT_ServiceResource__c: { value: resourceId }
        }
    };
}

function interpreterResult(id, ...genders) {
    return {
        uiapi: {
            query: {
                ServiceResource: { edges: [{ node: { Id: id } }] },
                Person__c: {
                    edges: genders.map((value) => ({ node: { INT_Sex__c: { value } } }))
                }
            }
        }
    };
}

async function loadAssignment(preferred, actual, resourceId = RESOURCE_ID, status = 'Scheduled') {
    await flushPromises();
    getRecord.emit(appointment(preferred, resourceId, status));
    await flushPromises();
    graphql.emit(interpreterResult(resourceId, actual), (config) => config.variables?.resourceId === resourceId);
    await flushPromises();
}

function mountBanner(inputs = { recordId: RECORD_ID }) {
    const element = createElement('c-hot_gender-mismatch-banner', { is: HotGenderMismatchBanner });
    Object.assign(element, inputs);
    document.body.appendChild(element);
    return element;
}

afterEach(() => {
    document.body.replaceChildren();
    window.localStorage.clear();
    jest.restoreAllMocks();
});

it.each([
    ['Kvinne', 'Mann'],
    ['Mann', 'Kvinne'],
    ['Kvinne', 'Ukjent']
])('shows a mismatch for preference %s and resource %s', async (preferred, actual) => {
    const element = mountBanner();
    await loadAssignment(preferred, actual);

    const banner = element.shadowRoot.querySelector('[role="status"]');
    expect(banner).not.toBeNull();
    expect(banner.textContent).toContain(`Ønsket kjønn: ${preferred}. Tolkens kjønn: ${actual}.`);
});

it.each([
    ['Kvinne', 'Kvinne'],
    ['Ukjent', 'Ukjent'],
    ['Kvinne', null],
    ['Kvinne', '   '],
    ['', 'Mann']
])('hides the banner without a mismatch (%s, %s)', async (preferred, actual) => {
    const element = mountBanner();
    await loadAssignment(preferred, actual);

    expect(element.shadowRoot.textContent.trim()).toBe('');
});

it('remembers dismissal across remounts but shows changed mismatches', async () => {
    let element = mountBanner();
    await loadAssignment('Kvinne', 'Mann');
    element.shadowRoot.querySelector('button').click();
    await flushPromises();
    expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();

    element.remove();
    element = mountBanner();
    await loadAssignment('Kvinne', 'Mann');
    expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();

    await loadAssignment('Kvinne', 'Mann', '0Hn000000000002AAA');
    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();

    element.shadowRoot.querySelector('button').click();
    await loadAssignment('Mann', 'Ukjent', '0Hn000000000002AAA');
    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();
});

it('updates the banner when the mismatch is resolved', async () => {
    const element = mountBanner();
    await loadAssignment('Kvinne', 'Mann');
    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();

    graphql.emit(interpreterResult(RESOURCE_ID, 'Kvinne'));
    await flushPromises();
    expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();
});

it('shows a mismatch after direct assignment', async () => {
    const element = mountBanner();
    await loadAssignment('Kvinne', 'Mann', RESOURCE_ID, 'Dispatched');

    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();
});

it.each([
    ['Released to Freelance', 'Kvinne', RESOURCE_ID],
    ['None', 'Kvinne', RESOURCE_ID],
    ['Completed', 'Kvinne', RESOURCE_ID],
    ['Scheduled', null, RESOURCE_ID],
    ['Dispatched', 'Kvinne', null]
])('skips the interpreter lookup for %s, preference %s and resource %s', async (status, preferred, id) => {
    const element = mountBanner();
    await flushPromises();
    getRecord.emit(appointment(preferred, id, status));
    await flushPromises();

    expect(graphql.getLastConfig().variables).toBeUndefined();
    expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();
    expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
});

it('removes a stale mismatch without displaying an error when the interpreter lookup fails', async () => {
    const logError = jest.spyOn(console, 'error').mockImplementation(() => {});
    const element = mountBanner();
    await loadAssignment('Kvinne', 'Mann');
    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();
    graphql.emitErrors([{ extensions: { errorCode: 'INSUFFICIENT_ACCESS' }, message: 'Private details' }]);
    await flushPromises();
    expect(element.shadowRoot.textContent.trim()).toBe('');
    expect(logError).toHaveBeenCalledWith('hot_genderMismatchBanner interpreter lookup failed', 'INSUFFICIENT_ACCESS');
});

it('requires exactly one matching person before showing the warning', async () => {
    const element = mountBanner({ requestedGender: 'Kvinne', selectedResourceId: RESOURCE_ID });
    graphql.emit(interpreterResult(RESOURCE_ID, 'Mann'));
    await flushPromises();
    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();
    graphql.emit(interpreterResult(RESOURCE_ID));
    await flushPromises();
    expect(element.shadowRoot.textContent.trim()).toBe('');
    graphql.emit(interpreterResult(RESOURCE_ID, 'Mann', 'Kvinne'));
    await flushPromises();
    expect(element.shadowRoot.textContent.trim()).toBe('');
});

it('checks the current flow selection before save and ignores stale results after changing or clearing it', async () => {
    const element = mountBanner({ requestedGender: 'Kvinne' });
    const secondId = '0Hn000000000002AAA';
    const first = interpreterResult(RESOURCE_ID, 'Mann');
    const second = interpreterResult(secondId, 'Kvinne');
    const warning = () => element.shadowRoot.querySelector('[role="status"]');
    expect(warning()).toBeNull();

    element.selectedResourceId = RESOURCE_ID;
    await flushPromises();
    expect(graphql.getLastConfig().variables.resourceId).toBe(RESOURCE_ID);
    graphql.emit(first);
    await flushPromises();
    expect(warning().textContent).toContain('Ønsket kjønn: Kvinne. Tolkens kjønn: Mann.');

    element.selectedResourceId = secondId;
    await flushPromises();
    expect(warning()).toBeNull();
    graphql.emit(second);
    graphql.emit(first);
    await flushPromises();
    expect(warning()).toBeNull();

    element.selectedResourceId = RESOURCE_ID;
    await flushPromises();
    graphql.emit(first);
    await flushPromises();
    expect(warning()).not.toBeNull();
    element.selectedResourceId = '';
    await flushPromises();
    expect(warning()).toBeNull();
});

it('keeps modal dismissal separate from the saved appointment', async () => {
    const modal = mountBanner({ requestedGender: 'Mann', selectedResourceId: RESOURCE_ID });
    graphql.emit(interpreterResult(RESOURCE_ID, 'Kvinne'));
    await flushPromises();
    modal.shadowRoot.querySelector('button').click();
    await flushPromises();
    expect(modal.shadowRoot.querySelector('[role="status"]')).toBeNull();
    expect(window.localStorage.length).toBe(0);
    modal.remove();

    const page = mountBanner();
    await loadAssignment('Mann', 'Kvinne');
    expect(page.shadowRoot.querySelector('[role="status"]')).not.toBeNull();
});

it('stays blank on a failed Flow lookup and shows a mismatch after recovery', async () => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    const element = mountBanner({ requestedGender: 'Kvinne', selectedResourceId: RESOURCE_ID });
    graphql.emitErrors([{ message: 'Lookup failed' }]);
    await flushPromises();
    expect(element.shadowRoot.textContent.trim()).toBe('');
    graphql.emit(interpreterResult(RESOURCE_ID, 'Mann'));
    await flushPromises();
    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();
});

it('logs appointment loading failures without displaying an error', async () => {
    const logError = jest.spyOn(console, 'error').mockImplementation(() => {});
    const element = mountBanner();
    getRecord.error();
    await flushPromises();

    expect(element.shadowRoot.textContent.trim()).toBe('');
    expect(logError).toHaveBeenCalled();
});

it('still displays the warning when browser storage is unavailable', async () => {
    const logError = jest.spyOn(console, 'error').mockImplementation(() => {});
    jest.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
        throw new Error('Storage unavailable');
    });
    jest.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
        throw new Error('Storage unavailable');
    });
    const element = mountBanner();
    await loadAssignment('Kvinne', 'Mann');
    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();

    element.shadowRoot.querySelector('button').click();
    await flushPromises();
    expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();
    expect(logError).toHaveBeenCalledTimes(2);
});
