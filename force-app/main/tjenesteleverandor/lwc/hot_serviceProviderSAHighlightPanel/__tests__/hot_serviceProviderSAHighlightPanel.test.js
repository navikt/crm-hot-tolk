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
            details: [
                { id: 'status', label: 'Status', value: 'Bekreftet' },
                { id: 'workType', label: 'Arbeidstype', value: 'TS - Tegnspråk' }
            ]
        });
        document.body.appendChild(element);

        expect(element.shadowRoot.querySelector('h2').textContent).toBe('Oppdrag SA-482649');
        expect(element.shadowRoot.querySelector('.account-name').textContent).toBe('Bruker: Testkonto');
        expect(element.shadowRoot.querySelector('.subject').textContent).toBe('Tema: Tolking ved samtale');
        expect([...element.shadowRoot.querySelectorAll('dd')].map((value) => value.textContent)).toEqual([
            'Bekreftet',
            '/TS - Tegnspråk'
        ]);

        element.details = [{ id: 'status', label: 'Status', value: 'Tildelt' }];
        await Promise.resolve();

        expect(element.shadowRoot.querySelector('dd').textContent).toBe('Tildelt');
    });

    it('omits the account name when it is unavailable', () => {
        const element = createElement('c-hot_service-provider-s-a-highlight-panel', {
            is: HotServiceProviderSAHighlightPanel
        });
        element.subject = 'Tolking ved samtale';
        document.body.appendChild(element);

        expect(element.shadowRoot.querySelector('.account-name')).toBeNull();
        expect(element.shadowRoot.querySelector('.subject').textContent).toBe('Tema: Tolking ved samtale');
    });

    it('hides an empty action row and renders updated buttons below the heading', async () => {
        const element = createElement('c-hot_service-provider-s-a-highlight-panel', {
            is: HotServiceProviderSAHighlightPanel
        });
        document.body.appendChild(element);
        expect(element.shadowRoot.querySelector('.panel-actions')).toBeNull();

        element.buttons = [{ label: 'Reserver eller tildel tolk', value: 'assign-or-reserve' }];
        await Promise.resolve();
        expect([...element.shadowRoot.querySelectorAll('button')].map((button) => button.textContent.trim())).toEqual([
            'Reserver eller tildel tolk'
        ]);
        expect(element.shadowRoot.querySelector('.panel-actions').previousElementSibling.className).toBe(
            'panel-heading'
        );

        element.buttons = [
            { label: 'Endre tolk', value: 'change-interpreter' },
            { label: 'Fjern tolk', value: 'remove-interpreter' }
        ];
        await Promise.resolve();
        expect([...element.shadowRoot.querySelectorAll('button')].map((button) => button.textContent.trim())).toEqual([
            'Endre tolk',
            'Fjern tolk'
        ]);

        element.buttons = [];
        await Promise.resolve();
        expect(element.shadowRoot.querySelector('.panel-actions')).toBeNull();
    });

    it.each(['assign-or-reserve', 'change-interpreter', 'remove-interpreter'])(
        'emits the %s action value only when enabled',
        async (value) => {
            const element = createElement('c-hot_service-provider-s-a-highlight-panel', {
                is: HotServiceProviderSAHighlightPanel
            });
            element.buttons = [{ label: 'Tolkehandling', value, disabled: true }];
            const handler = jest.fn();
            element.addEventListener('action', handler);
            document.body.appendChild(element);

            const button = element.shadowRoot.querySelector('button');
            button.click();
            expect(handler).not.toHaveBeenCalled();

            element.buttons = [{ label: 'Tolkehandling', value, disabled: false }];
            await Promise.resolve();
            button.click();
            expect(handler).toHaveBeenCalledTimes(1);
            expect(handler.mock.calls[0][0].detail).toEqual({ value });
        }
    );
});
