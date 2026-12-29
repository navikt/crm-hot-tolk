import { createElement } from '@lwc/engine-dom';
import { open } from 'lightning/modal';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import HotTindServiceAppointmentPanelBot from 'c/hot_tindServiceAppointmentPanelBot';

jest.mock('@salesforce/customPermission/HOT_AccessToFormidlerActions', () => ({ __esModule: true, default: true }), {
    virtual: true
});
jest.mock('@salesforce/customPermission/HOT_DeleteFiles', () => ({ __esModule: true, default: undefined }), {
    virtual: true
});

const recordId = 'appointment-id';
const permission = jest.requireMock('@salesforce/customPermission/HOT_AccessToFormidlerActions');

function renderPanel(isReleased) {
    const element = createElement('c-hot-tind-service-appointment-panel-bot', {
        is: HotTindServiceAppointmentPanelBot
    });
    element.recordId = recordId;
    element.objectInfo = { updateable: true };
    element.appointment = { fields: { HOT_IsReleasedToTjenesteleverandor__c: { value: isReleased } } };
    document.body.appendChild(element);
    return element.shadowRoot;
}

afterEach(() => {
    document.body.replaceChildren();
    permission.default = true;
    jest.clearAllMocks();
});

it('puts the transfer button last when the appointment has not been released', () => {
    const buttons = renderPanel(false).querySelectorAll('button');
    expect(buttons.length).toBeGreaterThan(1);
    expect(buttons[buttons.length - 1].textContent).toBe('Overfør til leverandør');
});

it.each([true, undefined])('hides the transfer button when the release flag is %s', (isReleased) => {
    expect(renderPanel(isReleased).querySelector('[data-action="transferToProvider"]')).toBeNull();
});

it('hides the transfer button without Formidler access', () => {
    permission.default = undefined;
    jest.isolateModules(() => {
        const { createElement: createIsolatedElement } = require('@lwc/engine-dom');
        const { default: Panel } = require('c/hot_tindServiceAppointmentPanelBot');
        const element = createIsolatedElement('c-panel-without-formidler-access', { is: Panel });
        element.appointment = { fields: { HOT_IsReleasedToTjenesteleverandor__c: { value: false } } };
        document.body.appendChild(element);
        expect(element.shadowRoot.querySelector('[data-action="transferToProvider"]')).toBeNull();
    });
});

it('runs the single-appointment transfer flow and refreshes the record on completion', async () => {
    open.mockResolvedValueOnce('FINISHED');
    renderPanel(false).querySelector('[data-action="transferToProvider"]').click();

    expect(open).toHaveBeenCalledWith(
        expect.objectContaining({ flowApiName: 'HOT_ReleaseToTjenesteleverandor', recordId })
    );
    await Promise.resolve();
    expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([{ recordId }]);
});
