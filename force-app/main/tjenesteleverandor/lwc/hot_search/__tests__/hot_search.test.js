import { createElement } from 'lwc';
import HotSearch from 'c/hot_search';
import searchRecords from '@salesforce/apex/HOT_SearchController.search';
import { GenerateUrl } from 'lightning/navigation';
import USER_ID from '@salesforce/user/Id';

jest.mock('@salesforce/apex/HOT_SearchController.search', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/community/basePath', () => ({ __esModule: true, default: '/leverandor/s' }), { virtual: true });

const flushPromises = async () => {
    for (let i = 0; i < 12; i++) {
        await Promise.resolve();
    }
};

const appointmentCategory = {
    objectType: 'ServiceAppointment',
    label: 'Oppdrag',
    displayFields: ['HOT_FreelanceSubject__c', 'AppointmentNumber', 'Status'],
    records: Array.from({ length: 5 }, (_, i) => ({
        id: `appointment-${i}`,
        fields: { HOT_FreelanceSubject__c: `Oppdrag ${i}`, AppointmentNumber: `SA-${i}`, Status: 'Accepted' }
    })),
    totalCount: 6,
    hasMore: true,
    nextId: 'appointment-4'
};

const threadCategory = {
    objectType: 'Thread__c',
    label: 'Samtaler',
    displayFields: [
        'CRM_Thread_Type__c',
        'HOT_ServiceAppointment__r.HOT_FreelanceSubject__c',
        'HOT_ServiceAppointment__r.AppointmentNumber'
    ],
    records: [
        {
            id: 'thread-1',
            fields: {
                CRM_Thread_Type__c: 'HOT_TJENESTELEVERANDOR-FORMIDLER',
                'HOT_ServiceAppointment__r.HOT_FreelanceSubject__c': 'Møte',
                'HOT_ServiceAppointment__r.AppointmentNumber': 'SA-123'
            }
        }
    ],
    totalCount: 1,
    hasMore: false
};

const resourceCategory = {
    objectType: 'ServiceResource',
    label: 'Tjenesteressurser',
    displayFields: ['Name'],
    records: [{ id: 'resource-1', fields: { Name: 'Tolk' } }],
    totalCount: 1,
    hasMore: false
};

const allObjectTypes = ['ServiceAppointment', 'ServiceResource', 'Thread__c'];

function returnRequestedCategories() {
    searchRecords.mockImplementation(({ objectTypes }) =>
        Promise.resolve(
            [appointmentCategory, threadCategory, resourceCategory].filter((category) =>
                objectTypes?.includes(category.objectType)
            )
        )
    );
}

function mount(recordSearch = true) {
    const element = createElement('c-hot-search', { is: HotSearch });
    element.recordSearch = recordSearch;
    document.body.appendChild(element);
    return element;
}

async function open(element) {
    element.shadowRoot.querySelector('.search-trigger').click();
    await flushPromises();
}

async function search(element, term = 'tolk') {
    const input = element.shadowRoot.querySelector('input');
    input.value = term;
    input.dispatchEvent(new CustomEvent('input'));
    jest.advanceTimersByTime(1300);
    await flushPromises();
}

function toggle(element, value) {
    element.shadowRoot
        .querySelector('c-hot_chips')
        .dispatchEvent(new CustomEvent('toggle', { detail: { chip: { value } } }));
}

describe('c-hot-search record search', () => {
    beforeEach(() => {
        jest.useFakeTimers();
        sessionStorage.clear();
        searchRecords.mockReset();
        searchRecords.mockResolvedValue([appointmentCategory, threadCategory]);
        GenerateUrl.mockReset();
        GenerateUrl.mockImplementation((page) =>
            Promise.resolve(
                page.type === 'standard__webPage'
                    ? page.attributes.url
                    : `/s/${page.attributes.name}?c__recordId=${page.state.c__recordId}`
            )
        );
        HTMLDialogElement.prototype.showModal = jest.fn(function () {
            this.open = true;
        });
        HTMLDialogElement.prototype.close = jest.fn(function () {
            this.open = false;
        });
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllTimers();
        jest.useRealTimers();
    });

    it('opens from an icon and searches all categories with no filters selected', async () => {
        returnRequestedCategories();
        const element = mount();
        expect(element.shadowRoot.querySelector('input')).toBeNull();
        expect(element.shadowRoot.querySelector('img').src).toContain('/Interface/MagnifyingGlass.svg');
        await open(element);
        expect(element.shadowRoot.querySelector('dialog').open).toBe(true);
        expect(element.shadowRoot.querySelector('c-hot_chips').items.every((item) => !item.selected)).toBe(true);
        await search(element);
        expect(searchRecords).toHaveBeenLastCalledWith({
            searchTerm: 'tolk',
            objectTypes: allObjectTypes,
            afterId: null
        });
        expect(
            [...element.shadowRoot.querySelectorAll('.category-heading')].map((heading) => heading.textContent)
        ).toEqual(['Oppdrag', 'Samtaler', 'Tjenesteressurser']);
        expect(element.shadowRoot.querySelector('.search-status').textContent.trim()).toBe('');
    });

    it('waits 1300 ms after the last input before searching', async () => {
        const element = mount();
        await open(element);
        const input = element.shadowRoot.querySelector('input');
        input.value = 'tol';
        input.dispatchEvent(new CustomEvent('input'));
        jest.advanceTimersByTime(1299);
        await flushPromises();
        expect(searchRecords).not.toHaveBeenCalled();
        input.value = 'tolk';
        input.dispatchEvent(new CustomEvent('input'));
        jest.advanceTimersByTime(1299);
        await flushPromises();
        expect(searchRecords).not.toHaveBeenCalled();
        jest.advanceTimersByTime(1);
        await flushPromises();
        expect(searchRecords).toHaveBeenCalledTimes(1);
        expect(searchRecords).toHaveBeenCalledWith({
            searchTerm: 'tolk',
            objectTypes: allObjectTypes,
            afterId: null
        });
    });

    it('requires three trimmed characters, including on submit and filter changes', async () => {
        const element = mount();
        await open(element);
        for (const term of ['a', 'ab', ' ab ']) {
            await search(element, term);
            element.shadowRoot
                .querySelector('input')
                .dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }));
            await flushPromises();
            expect(searchRecords).not.toHaveBeenCalled();
            expect(element.shadowRoot.querySelector('.search-status').textContent.trim()).toBe(
                'Skriv minst 3 tegn for å søke.'
            );
        }
        toggle(element, 'ServiceAppointment');
        await flushPromises();
        expect(searchRecords).not.toHaveBeenCalled();
        await search(element, ' tol ');
        expect(searchRecords).toHaveBeenCalledTimes(1);
        expect(searchRecords).toHaveBeenCalledWith({
            searchTerm: 'tol',
            objectTypes: ['ServiceAppointment'],
            afterId: null
        });
        await search(element, 'to');
        expect(searchRecords).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelectorAll('a.search-result')).toHaveLength(0);
    });

    it('cancels a pending search when the term becomes shorter than three characters', async () => {
        const element = mount();
        await open(element);
        const input = element.shadowRoot.querySelector('input');
        input.value = 'tol';
        input.dispatchEvent(new CustomEvent('input'));
        jest.advanceTimersByTime(1000);
        await search(element, 'to');
        expect(searchRecords).not.toHaveBeenCalled();
    });

    it('locks background scrolling until the modal closes and restores existing page styles', async () => {
        const page = document.scrollingElement || document.documentElement;
        const originalStyle = page.style.cssText;
        const element = mount();
        try {
            page.style.setProperty('overflow', 'scroll', 'important');
            await open(element);
            expect(page.style.getPropertyValue('overflow')).toBe('hidden');
            await search(element);
            expect(page.style.getPropertyValue('overflow')).toBe('hidden');
            element.shadowRoot.querySelector('.modal-close').click();
            await flushPromises();
            expect(page.style.getPropertyValue('overflow')).toBe('scroll');
            expect(page.style.getPropertyPriority('overflow')).toBe('important');
            await open(element);
            document.body.removeChild(element);
            expect(page.style.getPropertyValue('overflow')).toBe('scroll');
            expect(page.style.getPropertyPriority('overflow')).toBe('important');
        } finally {
            element.closeResults();
            page.style.cssText = originalStyle;
        }
    });

    it('removes its scroll lock on Escape without leaving an inline overflow style', async () => {
        const page = document.scrollingElement || document.documentElement;
        const element = mount();
        expect(page.style.getPropertyValue('overflow')).toBe('');
        await open(element);
        expect(page.style.getPropertyValue('overflow')).toBe('hidden');
        element.shadowRoot
            .querySelector('input')
            .dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
        await flushPromises();
        expect(page.style.getPropertyValue('overflow')).toBe('');
        expect(element.shadowRoot.querySelector('dialog')).toBeNull();
    });

    it('toggles Norwegian search tips above the search field without changing the search', async () => {
        const element = mount();
        await open(element);
        const button = element.shadowRoot.querySelector('c-hot_button');
        expect(button.buttonLabel).toBe('Søketips');
        expect(button.size).toBe('xsmall');
        expect(element.shadowRoot.querySelector('.search-tips-toggle img').src).toContain(
            '/Nature_and_animals/Sparkles.svg'
        );
        expect(element.shadowRoot.querySelector('.search-tips')).toBeNull();
        button.dispatchEvent(new CustomEvent('buttonclick'));
        await flushPromises();
        const tips = element.shadowRoot.querySelector('.search-tips');
        expect(tips.previousElementSibling.className).toBe('modal-header');
        expect(tips.nextElementSibling.classList.contains('modal-search')).toBe(true);
        expect([...tips.querySelectorAll('li')].map((item) => item.textContent.replace(/\s+/g, ' ').trim())).toEqual([
            'Oppdrag: Tema eller oppdragsnummer.',
            'Samtaler: Tema eller oppdragsnummer på det tilknyttede oppdraget.',
            'Tjenesteressurser: Navn på tjenesteressursen.'
        ]);
        expect(button.ariaLabel).toBe('Skjul søketips');
        expect(searchRecords).not.toHaveBeenCalled();
        button.dispatchEvent(new CustomEvent('buttonclick'));
        await flushPromises();
        expect(element.shadowRoot.querySelector('.search-tips')).toBeNull();
        expect(button.ariaLabel).toBe('Vis søketips');
    });

    it('hides search tips when the search modal is closed and reopened', async () => {
        const element = mount();
        await open(element);
        element.shadowRoot.querySelector('c-hot_button').dispatchEvent(new CustomEvent('buttonclick'));
        await flushPromises();
        expect(element.shadowRoot.querySelector('.search-tips')).not.toBeNull();
        element.shadowRoot.querySelector('.modal-close').click();
        await flushPromises();
        await open(element);
        expect(element.shadowRoot.querySelector('.search-tips')).toBeNull();
    });

    it('filters by selected buttons and returns to all categories when the last is deselected', async () => {
        returnRequestedCategories();
        const element = mount();
        await open(element);
        await search(element);
        toggle(element, 'Thread__c');
        await flushPromises();
        expect(searchRecords).toHaveBeenLastCalledWith({
            searchTerm: 'tolk',
            objectTypes: ['Thread__c'],
            afterId: null
        });
        expect(
            [...element.shadowRoot.querySelectorAll('.category-heading')].map((heading) => heading.textContent)
        ).toEqual(['Samtaler']);
        toggle(element, 'ServiceAppointment');
        await flushPromises();
        expect(searchRecords.mock.calls.at(-1)[0].objectTypes).toEqual(['ServiceAppointment', 'Thread__c']);
        expect(element.shadowRoot.querySelectorAll('.search-category')).toHaveLength(2);
        toggle(element, 'Thread__c');
        toggle(element, 'ServiceAppointment');
        await flushPromises();
        expect(searchRecords.mock.calls.at(-1)[0].objectTypes).toEqual(allObjectTypes);
        expect(element.shadowRoot.querySelectorAll('.search-category')).toHaveLength(3);
    });

    it('retries a saved empty unfiltered search when reopened without editing the query', async () => {
        sessionStorage.setItem(
            `hot-record-search:${USER_ID}`,
            JSON.stringify({
                value: 'tolk',
                selectedObjectTypes: [],
                categories: [],
                searchedValue: 'tolk'
            })
        );
        returnRequestedCategories();
        const element = mount();
        await open(element);
        expect(element.shadowRoot.querySelector('input').value).toBe('tolk');
        expect(searchRecords).toHaveBeenCalledWith({
            searchTerm: 'tolk',
            objectTypes: allObjectTypes,
            afterId: null
        });
        expect(element.shadowRoot.querySelectorAll('.search-category')).toHaveLength(3);
    });

    it('clears only the search field and results, keeping the dialog open and the filter selected', async () => {
        const element = mount();
        await open(element);
        toggle(element, 'Thread__c');
        await search(element);
        element.shadowRoot.querySelector('.clear-button').click();
        await flushPromises();
        expect(element.shadowRoot.querySelector('dialog').open).toBe(true);
        expect(element.shadowRoot.querySelector('input').value).toBe('');
        expect(element.shadowRoot.querySelectorAll('.search-result')).toHaveLength(0);
        expect(
            element.shadowRoot.querySelector('c-hot_chips').items.find((item) => item.value === 'Thread__c').selected
        ).toBe(true);
        expect(HTMLDialogElement.prototype.close).not.toHaveBeenCalled();
    });

    it('renders appointment numbers, status and thread tags, and navigable links for every type', async () => {
        searchRecords.mockResolvedValue([appointmentCategory, threadCategory, resourceCategory]);
        const element = mount();
        await open(element);
        await search(element);
        const links = [...element.shadowRoot.querySelectorAll('a.search-result')];
        expect(links).toHaveLength(7);
        expect(links[0].textContent).toContain('Oppdragsnummer: SA-0');
        expect(links[0].querySelector('c-hot_tag').label).toBe('Accepted');
        expect(links[5].querySelector('c-hot_tag').label).toBe('Samtale med Nav');
        expect([...links[5].querySelectorAll('span')].map((line) => line.textContent)).toEqual([
            'Møte',
            'Oppdragsnummer: SA-123'
        ]);
        expect(links[0].getAttribute('href')).toBe('/s/Oppdragsdetaljer__c?c__recordId=appointment-0');
        expect(links[5].getAttribute('href')).toBe('/leverandor/s/samtaler?recordId=thread-1');
        expect(links[6].getAttribute('href')).toBe('/s/Tjenesteressursdetaljer__c?c__recordId=resource-1');
        links[0].dispatchEvent(new MouseEvent('click', { ctrlKey: true, cancelable: true }));
        await flushPromises();
        expect(element.shadowRoot.querySelector('dialog').open).toBe(true);
    });

    it('updates saved result formatting when restoring an earlier search', async () => {
        sessionStorage.setItem(
            `hot-record-search:${USER_ID}`,
            JSON.stringify({
                value: 'oppdrag',
                selectedObjectTypes: [],
                searchedValue: 'oppdrag',
                categories: [
                    {
                        ...appointmentCategory,
                        displayFields: ['SchedStartTime', 'SchedEndTime'],
                        records: [
                            {
                                id: 'appointment-1',
                                fields: {
                                    SchedStartTime: '2026-12-04T08:05:00.000Z',
                                    SchedEndTime: '2026-12-04T10:45:00.000Z'
                                },
                                lines: [
                                    {
                                        key: 'SchedStartTime',
                                        value: 'Start: 4.12.2026, 09:05',
                                        className: 'result-title'
                                    }
                                ],
                                accessibleLabel: 'Start: 4.12.2026, 09:05',
                                url: '/s/Oppdragsdetaljer__c?c__recordId=appointment-1'
                            }
                        ]
                    }
                ]
            })
        );
        const element = mount();
        await open(element);
        const link = element.shadowRoot.querySelector('a.search-result');
        expect(link.textContent.trim()).toBe('04.12.2026 09:05 - 11:45');
        expect(link.getAttribute('aria-label')).toBe('04.12.2026 09:05 - 11:45');
        expect(searchRecords).not.toHaveBeenCalled();
    });

    it.each([
        ['2026-12-04T08:05:00.000Z', '2026-12-04T10:45:00.000Z', '04.12.2026 09:05 - 11:45'],
        ['2026-06-05T07:05:00.000Z', '2026-06-05T09:45:00.000Z', '05.06.2026 09:05 - 11:45']
    ])('renders a single Norwegian appointment time range for %s', async (start, end, expected) => {
        searchRecords.mockResolvedValue([
            {
                ...appointmentCategory,
                displayFields: ['HOT_FreelanceSubject__c', 'SchedStartTime', 'SchedEndTime'],
                records: [
                    {
                        id: 'appointment-1',
                        fields: { HOT_FreelanceSubject__c: 'Oppdrag', SchedStartTime: start, SchedEndTime: end }
                    }
                ]
            }
        ]);
        const element = mount();
        await open(element);
        await search(element);
        const links = [...element.shadowRoot.querySelectorAll('a.search-result')];
        expect(links).toHaveLength(1);
        for (const link of links) {
            const times = [...link.querySelectorAll('span')].filter((span) => span.textContent.includes('09:05'));
            expect(times).toHaveLength(1);
            expect(times[0].textContent).toBe(expected);
            expect(link.getAttribute('aria-label')).toContain(expected);
            expect(link.textContent).not.toContain('Start:');
            expect(link.textContent).not.toContain('Slutt:');
        }
    });

    it.each([
        ['2026-12-04T08:05:00.000Z', null, 'Start:'],
        [null, '2026-12-04T10:45:00.000Z', 'Slutt:'],
        [null, null, null]
    ])('keeps incomplete appointment times readable (%s, %s)', async (start, end, expectedLabel) => {
        searchRecords.mockResolvedValue([
            {
                ...appointmentCategory,
                displayFields: ['HOT_FreelanceSubject__c', 'SchedStartTime', 'SchedEndTime'],
                records: [
                    {
                        id: 'appointment-1',
                        fields: { HOT_FreelanceSubject__c: 'Oppdrag', SchedStartTime: start, SchedEndTime: end }
                    }
                ]
            }
        ]);
        const element = mount();
        await open(element);
        await search(element);
        const link = element.shadowRoot.querySelector('a.search-result');
        expect(link.querySelectorAll('span')).toHaveLength(expectedLabel ? 2 : 1);
        if (expectedLabel) {
            expect(link.textContent).toContain(expectedLabel);
        }
        expect(link.textContent).not.toContain('Invalid Date');
        expect(link.textContent).not.toContain('1970');
    });

    it('labels each load more button with its result type', async () => {
        searchRecords.mockResolvedValue(
            [appointmentCategory, threadCategory, resourceCategory].map((category) => ({ ...category, hasMore: true }))
        );
        const element = mount();
        await open(element);
        await search(element);
        expect(
            [...element.shadowRoot.querySelectorAll('.load-more')].map((button) => button.textContent.trim())
        ).toEqual(['Vis flere oppdrag', 'Vis flere samtaler', 'Vis flere tjenesteressurser']);
    });

    it('appends the next page only for the requested category', async () => {
        const element = mount();
        await open(element);
        await search(element);
        expect(element.shadowRoot.querySelectorAll('.search-category')[0].querySelectorAll('a')).toHaveLength(5);
        searchRecords.mockResolvedValue([
            {
                ...appointmentCategory,
                records: [{ id: 'appointment-5', fields: { HOT_FreelanceSubject__c: 'Oppdrag 5' } }],
                hasMore: false,
                nextId: 'appointment-5'
            }
        ]);
        element.shadowRoot.querySelector('.load-more').click();
        await flushPromises();
        expect(searchRecords).toHaveBeenLastCalledWith({
            searchTerm: 'tolk',
            objectTypes: ['ServiceAppointment'],
            afterId: 'appointment-4'
        });
        const categories = element.shadowRoot.querySelectorAll('.search-category');
        expect(categories[0].querySelectorAll('a')).toHaveLength(6);
        expect(categories[1].querySelectorAll('a')).toHaveLength(1);
        expect(element.shadowRoot.querySelector('.load-more')).toBeNull();
    });

    it('restores the term, filters and loaded results after selecting a result and remounting', async () => {
        const element = mount();
        await open(element);
        toggle(element, 'ServiceAppointment');
        await search(element, 'oppdrag');
        searchRecords.mockResolvedValueOnce([
            {
                ...appointmentCategory,
                records: [{ id: 'appointment-5', fields: { HOT_FreelanceSubject__c: 'Oppdrag 5' } }],
                hasMore: false,
                nextId: 'appointment-5'
            }
        ]);
        element.shadowRoot.querySelector('.load-more').click();
        await flushPromises();
        const link = element.shadowRoot.querySelector('a');
        link.addEventListener('click', (event) => event.preventDefault());
        link.click();
        await flushPromises();
        expect(element.shadowRoot.querySelector('dialog')).toBeNull();
        expect(element.shadowRoot.activeElement).toBe(element.shadowRoot.querySelector('.search-trigger'));
        await open(element);
        expect(element.shadowRoot.querySelectorAll('a')).toHaveLength(7);
        element.closeResults();
        document.body.removeChild(element);
        const restored = mount();
        await open(restored);
        expect(restored.shadowRoot.querySelector('input').value).toBe('oppdrag');
        expect(restored.shadowRoot.querySelector('c-hot_chips').items[0].selected).toBe(true);
        expect(restored.shadowRoot.querySelectorAll('a')).toHaveLength(7);
        expect(restored.shadowRoot.querySelector('.load-more')).toBeNull();
        expect(searchRecords).toHaveBeenCalledTimes(2);
    });

    it('ignores a pending response after clearing and displays search errors explicitly', async () => {
        let resolve;
        searchRecords.mockImplementationOnce(
            () =>
                new Promise((callback) => {
                    resolve = callback;
                })
        );
        const element = mount();
        await open(element);
        await search(element);
        element.shadowRoot.querySelector('.clear-button').click();
        resolve([appointmentCategory]);
        await flushPromises();
        expect(element.shadowRoot.querySelectorAll('a')).toHaveLength(0);
        const errorLog = jest.spyOn(console, 'error').mockImplementation(() => {});
        searchRecords.mockRejectedValueOnce(new Error('Search failed'));
        await search(element, 'nytt søk');
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Kunne ikke hente');
        expect(errorLog).toHaveBeenCalled();
        errorLog.mockRestore();
    });

    it('preserves ordinary input behavior when record search is disabled', async () => {
        const element = mount(false);
        expect(element.shadowRoot.querySelector('.search-trigger')).toBeNull();
        const onChange = jest.fn();
        element.addEventListener('change', onChange);
        await search(element);
        expect(onChange).toHaveBeenCalledWith(expect.objectContaining({ detail: { value: 'tolk' } }));
        element.shadowRoot.querySelector('.clear-button').click();
        await flushPromises();
        expect(element.value).toBe('');
        expect(element.shadowRoot.querySelector('dialog')).toBeNull();
        expect(searchRecords).not.toHaveBeenCalled();
    });
});
