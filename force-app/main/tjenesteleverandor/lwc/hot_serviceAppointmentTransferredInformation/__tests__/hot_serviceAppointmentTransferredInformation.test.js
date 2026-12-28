import { createElement } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import HotServiceAppointmentTransferredInformation from 'c/hot_serviceAppointmentTransferredInformation';

jest.mock('lightning/uiRecordApi', () => {
    const { createLdsTestWireAdapter } = require('@salesforce/wire-service-jest-util');
    return {
        ...jest.requireActual('lightning/uiRecordApi'),
        getRecord: createLdsTestWireAdapter(jest.fn())
    };
});

jest.mock(
    'c/hot_infoCard',
    () => {
        const { LightningElement, registerDecorators } = require('lwc');
        class InfoCard extends LightningElement {}
        registerDecorators(InfoCard, { publicProps: { title: {}, content: {}, type: {}, showIcon: {} } });
        return InfoCard;
    },
    { virtual: true }
);

async function renderCard(status) {
    const element = createElement('c-hot_service-appointment-transferred-information', {
        is: HotServiceAppointmentTransferredInformation
    });
    element.recordId = '08p000000000001AAA';
    document.body.appendChild(element);
    getRecord.emit({ fields: { HOT_TjenesteleverandorStatus__c: { value: status } } });
    await Promise.resolve();
    return element.shadowRoot.querySelector('article');
}

afterEach(() => {
    document.body.replaceChildren();
});

it.each(['Transferred', 'Accepted'])('preserves the transfer warning for %s', async (status) => {
    const card = await renderCard(status);
    expect(card.classList.contains('transfer-card_info')).toBe(false);
    expect(card.querySelector('c-hot_info-card')).toMatchObject({
        title: 'Oppdraget er overført til leverandør',
        type: 'warning',
        content:
            'Du skal ikke gjøre større endringer på oppdraget med mindre dette er avtalt med leverandør!\n' +
            'Leverandør vil få varsel når en endring har blitt gjort, og kan se dette i en endringslogg.'
    });
});

it.each([
    ['Expired', 'Akseptsfristen har utgått.'],
    ['Cannot Complete', 'Leverandør satt oppdraget til Udekket']
])('shows an information banner for %s', async (status, content) => {
    const card = await renderCard(status);
    expect(card.classList.contains('transfer-card_info')).toBe(true);
    expect(card.querySelector('c-hot_info-card')).toMatchObject({
        title: 'Oppdraget har tidligere vært overført til leverandør',
        type: 'info',
        content
    });
});

it('does not show a banner when the supplier status is empty', async () => {
    const card = await renderCard(null);
    expect(card.querySelector('c-hot_info-card')).toBeNull();
});
