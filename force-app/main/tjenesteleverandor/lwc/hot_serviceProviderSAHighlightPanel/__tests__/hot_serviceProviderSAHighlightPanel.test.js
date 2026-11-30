import { createElement } from 'lwc';
import HotServiceProviderSAHighlightPanel from 'c/hot_serviceProviderSAHighlightPanel';

jest.mock('c/hot_sharedFonts', () => ({ __esModule: true, default: [] }), { virtual: true });

describe('c-hot_service-provider-s-a-highlight-panel', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('renders the supplied summary and reflects updated appointment data', async () => {
        const element = createElement('c-hot_service-provider-s-a-highlight-panel', {
            is: HotServiceProviderSAHighlightPanel
        });
        Object.assign(element, {
            appointmentNumber: 'SA-482649',
            accountName: 'Testkonto',
            subject: 'Tolking ved samtale',
            providerStatus: 'Bekreftet',
            workTypeName: 'TS - Tegnspråk',
            assignmentType: 'Dagligliv',
            serviceTerritory: 'Oslo'
        });
        document.body.appendChild(element);

        expect(element.shadowRoot.querySelector('h2').textContent).toBe('Oppdrag SA-482649');
        expect(element.shadowRoot.querySelector('.account-name').textContent).toBe('Testkonto');
        expect(
            element.shadowRoot.querySelector('.account-name').nextElementSibling.querySelector('.subject')
        ).not.toBeNull();
        expect(element.shadowRoot.querySelector('.subject').textContent).toBe('Tolking ved samtale');
        expect([...element.shadowRoot.querySelectorAll('dd')].map((value) => value.textContent)).toEqual([
            '/Bekreftet',
            '/TS - Tegnspråk',
            '/Dagligliv',
            '/Oslo'
        ]);

        element.providerStatus = 'Tildelt';
        await Promise.resolve();

        expect(element.shadowRoot.querySelector('dd').textContent).toBe('/Tildelt');
    });

    it('omits the account name when it is unavailable', () => {
        const element = createElement('c-hot_service-provider-s-a-highlight-panel', {
            is: HotServiceProviderSAHighlightPanel
        });
        element.subject = 'Tolking ved samtale';
        document.body.appendChild(element);

        expect(element.shadowRoot.querySelector('.account-name')).toBeNull();
        expect(element.shadowRoot.querySelector('.subject').textContent).toBe('Tolking ved samtale');
    });
});
