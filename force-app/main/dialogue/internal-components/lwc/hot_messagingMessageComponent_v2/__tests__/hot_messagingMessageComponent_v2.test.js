import { createElement, LightningElement } from 'lwc';

const interpreter = 'HOT_TOLK-FORMIDLER';
const provider = 'HOT_TJENESTELEVERANDOR-FORMIDLER';
const providerInterpreter = 'HOT_TJENESTELEVERANDOR-TOLK';

const getServiceAppointment = jest.fn();
const getThreadTypes = jest.fn();
const getParticipants = jest.fn();

jest.doMock(
    '@salesforce/apex/HOT_MessageHelper.getServiceAppointmentInformationAndAccessCheck',
    () => ({ default: getServiceAppointment }),
    { virtual: true }
);
jest.doMock('@salesforce/apex/HOT_MessageHelper.getThreadTypesOfInterest', () => ({ default: getThreadTypes }), {
    virtual: true
});
jest.doMock(
    '@salesforce/apex/HOT_ThreadParticipants.getParticipantsByRelatedObjectAndThreadTypes',
    () => ({ default: getParticipants }),
    { virtual: true }
);

[
    'HOT_MessageHelper.createThreadDispatcher',
    'HOT_MessageHelper.getUserContactId',
    'HOT_MessageHelper.getAccountOnRequest',
    'HOT_MessageHelper.getRequestInformationAndAccessCheck',
    'HOT_MessageHelper.getWorkOrderInformationAndAccessCheck',
    'HOT_MessageHelper.getWageClaimInformationAndAccessCheck',
    'HOT_MessageHelper.getInterestedResourceInformationAndAccessCheck',
    'HOT_MessageHelper.getAccountOnWorkOrder',
    'HOT_MessageHelper.setLastMessageFrom',
    'HOT_ThreadDetailController.getThreadDetails',
    'HOT_ThreadDetailController.isOnlyEmployedInterpreter'
].forEach((method) => {
    jest.doMock(`@salesforce/apex/${method}`, () => ({ default: jest.fn() }), { virtual: true });
});

jest.doMock('c/hot_messagingThreadViewer', () => class extends LightningElement {}, { virtual: true });
jest.doMock('c/hot_messagingThreadViewerMock', () => class extends LightningElement {}, { virtual: true });

const Messaging = require('c/hot_messagingMessageComponent_v2').default;

afterEach(() => {
    document.body.replaceChildren();
    jest.resetAllMocks();
});

it.each([
    [false, false, ['Ny samtale med tolk'], ['Samtale med tolk']],
    [true, false, ['Ny samtale med tjenesteleverandør'], ['Samtale med tjenesteleverandør']],
    [true, true, ['Samtale med tjenesteleverandør'], ['Samtale med tjenesteleverandør']],
    [
        false,
        true,
        ['Ny samtale med tolk', 'Samtale med tjenesteleverandør'],
        ['Samtale med tolk', 'Samtale med tjenesteleverandør']
    ]
])(
    'shows the correct tabs and summary when released=%s and a provider thread exists=%s',
    async (released, hasProviderThread, expectedTabs, expectedSummary) => {
        getServiceAppointment.mockResolvedValue({ HOT_IsReleasedToTjenesteleverandor__c: released });
        getThreadTypes.mockResolvedValue([interpreter, provider, providerInterpreter]);
        getParticipants.mockResolvedValue({
            [interpreter]: {},
            [provider]: hasProviderThread ? { a01000000000001AAA: [] } : {},
            [providerInterpreter]: {}
        });

        const element = createElement('c-hot_messaging-message-component-v2', { is: Messaging });
        element.recordId = '08p000000000001AAA';
        element.objectApiName = 'ServiceAppointment';
        document.body.appendChild(element);
        await new Promise((resolve) => setTimeout(resolve, 0));

        const texts = (selector) =>
            Array.from(element.shadowRoot.querySelectorAll(selector), (node) => node.textContent.trim());

        expect(texts('[role="tab"]')).toEqual(['Oppsummering', ...expectedTabs]);
        expect(texts('[role="tab"].customTabButtonActive')).toEqual([
            hasProviderThread ? 'Samtale med tjenesteleverandør' : expectedTabs[0]
        ]);
        expect(texts('.conversationTitle')).toEqual(expectedSummary);
        expect(texts('.conversationCard p')).toEqual(released && hasProviderThread ? [] : ['Samtale ikke påbegynt.']);
    }
);
