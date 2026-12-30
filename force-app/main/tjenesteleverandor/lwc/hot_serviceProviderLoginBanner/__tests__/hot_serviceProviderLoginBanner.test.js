import { createElement } from '@lwc/engine-dom';
import HotServiceProviderLoginBanner from 'c/hot_serviceProviderLoginBanner';
import getMyNotifications from '@salesforce/apex/HOT_TLNotificationController.getMyNotifications';

jest.mock('@salesforce/community/basePath', () => ({ __esModule: true, default: '/leverandor/s' }), { virtual: true });

jest.mock(
    '@salesforce/customPermission/HOT_ServiceProviderViewDashboard',
    () => ({ __esModule: true, default: undefined }),
    { virtual: true }
);

jest.mock('lightning/uiRecordApi', () => {
    const { createLdsTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
    return { getRecord: createLdsTestWireAdapter(jest.fn()), getFieldValue: jest.fn() };
});

jest.mock(
    '@salesforce/apex/HOT_TLNotificationController.getMyNotifications',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

jest.mock('@salesforce/apex/HOT_TLNotificationController.markAllNotificationsAsRead', () => ({ default: jest.fn() }), {
    virtual: true
});

jest.mock(
    'c/hot_search',
    () => {
        const { LightningElement, registerDecorators } = require('lwc');
        class SearchStub extends LightningElement {
            closeResults() {}
        }
        registerDecorators(SearchStub, {
            publicMethods: ['closeResults'],
            publicProps: {
                label: { config: 0 },
                placeholder: { config: 0 },
                variant: { config: 0 },
                size: { config: 0 },
                recordSearch: { config: 0 }
            }
        });
        return { __esModule: true, default: SearchStub };
    },
    { virtual: true }
);

async function renderNotification(type, relatedObjectId) {
    const element = createElement('c-hot-service-provider-login-banner', { is: HotServiceProviderLoginBanner });
    document.body.appendChild(element);
    getMyNotifications.emit([
        {
            Id: 'notification-id',
            HOT_Subject__c: 'Ny melding',
            HOT_RelatedObjectType__c: type,
            HOT_RelatedObject__c: relatedObjectId,
            HOT_IsRead__c: true,
            CreatedDate: '2026-01-01T10:00:00Z'
        }
    ]);
    await Promise.resolve();
    element.shadowRoot.querySelector('.notification-button').click();
    await Promise.resolve();
    return element.shadowRoot.querySelector('.notification-item');
}

afterEach(() => {
    document.body.replaceChildren();
});

describe('Kontrollpanel navigation', () => {
    const permission = jest.requireMock('@salesforce/customPermission/HOT_ServiceProviderViewDashboard');
    const menus = ['.desktop-navigation', '.mobile-navigation'];

    function renderBanner() {
        let banner;
        jest.isolateModules(() => {
            const { createElement: createIsolatedElement } = require('@lwc/engine-dom');
            const { default: LoginBanner } = require('c/hot_serviceProviderLoginBanner');
            const element = createIsolatedElement('c-hot-service-provider-login-banner', { is: LoginBanner });
            document.body.appendChild(element);
            banner = element.shadowRoot;
        });
        return banner;
    }

    afterEach(() => {
        permission.default = undefined;
    });

    it('links to Kontrollpanel directly after Tjenesteressurser in both menus when allowed', () => {
        permission.default = true;
        const banner = renderBanner();

        for (const menu of menus) {
            const resources = banner.querySelector(`${menu} a[data-page-name="tjenesteressurser"]`);
            const dashboard = resources.nextElementSibling;
            expect(dashboard.textContent.trim()).toBe('Kontrollpanel');
            expect(dashboard.getAttribute('href')).toBe('/s/kontrollpanel');
            expect(dashboard.dataset.pageName).toBe('kontrollpanel');
        }
    });

    it('does not show Kontrollpanel in either menu without the permission', () => {
        const banner = renderBanner();

        for (const menu of menus) {
            expect(banner.querySelector(`${menu} a[data-page-name="tjenesteressurser"]`)).not.toBeNull();
            expect(banner.querySelector(`${menu} a[data-page-name="kontrollpanel"]`)).toBeNull();
        }
    });
});

describe('supplier notification links', () => {
    it('links a thread notification to that conversation under the portal base path', async () => {
        const notification = await renderNotification('threadTjenesteleverandor', 'thread-id');

        expect(notification.tagName).toBe('A');
        expect(notification.getAttribute('href')).toBe('/leverandor/s/samtaler?recordId=thread-id');
    });

    it('links a service appointment notification to the appointment details under the portal base path', async () => {
        const notification = await renderNotification('serviceAppointment', 'appointment-id');

        expect(notification.tagName).toBe('A');
        expect(notification.getAttribute('href')).toBe('/leverandor/s/oppdragsdetaljer?c__recordId=appointment-id');
    });

    it.each([
        ['a thread notification without an ID', 'threadTjenesteleverandor', null],
        ['a service appointment notification without an ID', 'serviceAppointment', null],
        ['a notification with an unknown type', 'noServiceAppointment', 'appointment-id']
    ])('renders %s without a link', async (_description, type, recordId) => {
        const notification = await renderNotification(type, recordId);

        expect(notification.textContent).toContain('Ny melding');
        expect(notification.hasAttribute('href')).toBe(false);
    });
});
