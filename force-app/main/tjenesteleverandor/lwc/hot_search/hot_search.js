import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import icons from '@salesforce/resourceUrl/aksel_ikoner';
import USER_ID from '@salesforce/user/Id';
import basePath from '@salesforce/community/basePath';
import searchRecords from '@salesforce/apex/HOT_SearchController.search';
import { formatDatetime, formatDatetimeinterval } from 'c/datetimeFormatterNorwegianTime';

const SEARCH_FILTERS = [
    { label: 'Oppdrag', value: 'ServiceAppointment', type: 'toggle', selected: false },
    { label: 'Tjenesteressurser', value: 'ServiceResource', type: 'toggle', selected: false },
    { label: 'Samtaler', value: 'Thread__c', type: 'toggle', selected: false }
];

const STORAGE_KEY = `hot-record-search:${USER_ID}`;

const THREAD_TYPE_LABELS = {
    'HOT_TJENESTELEVERANDOR-FORMIDLER': 'Samtale med Nav',
    'HOT_TJENESTELEVERANDOR-TOLK': 'Samtale med tolk',
    'HOT_TJENESTELEVERANDOR-HONORAR': 'Samtale om honorar'
};

const RESULT_COUNT_LABELS = {
    ServiceAppointment: { singular: 'oppdrag', plural: 'oppdrag' },
    Thread__c: { singular: 'samtale', plural: 'samtaler' },
    ServiceResource: { singular: 'tjenesteressurs', plural: 'tjenesteressurser' }
};

function formatResultField(field, value, fields) {
    if (value == null || value === '') {
        return null;
    }
    const fieldName = field.split('.').pop();
    switch (fieldName) {
        case 'CRM_Thread_Type__c':
            return THREAD_TYPE_LABELS[value] || value;
        case 'SchedStartTime': {
            const end = fields[field.replace(/SchedStartTime$/, 'SchedEndTime')];
            return end ? formatDatetimeinterval(value, end).replace(', ', ' ') : `Start: ${formatDatetime(value)}`;
        }
        case 'SchedEndTime': {
            const start = fields[field.replace(/SchedEndTime$/, 'SchedStartTime')];
            return start ? null : `Slutt: ${formatDatetime(value)}`;
        }
        case 'AppointmentNumber':
            return `Oppdragsnummer: ${value}`;
        default:
            return String(value);
    }
}

function formatResultRecord(record, category) {
    const lines = category.displayFields
        .map((field) => ({
            key: field,
            value: formatResultField(field, record.fields[field], record.fields),
            isTag: ['CRM_Thread_Type__c', 'Status'].includes(field.split('.').pop())
        }))
        .filter((line) => line.value !== null)
        .map((line, index) => ({
            ...line,
            className: index === 0 ? 'result-title' : 'result-text'
        }));
    return {
        ...record,
        lines,
        accessibleLabel: lines.map((line) => line.value).join('. ') || category.label
    };
}

function resultPageReference(objectType, recordId) {
    if (objectType === 'Thread__c') {
        return {
            type: 'standard__webPage',
            attributes: { url: `${basePath}/samtaler?recordId=${encodeURIComponent(recordId)}` }
        };
    }
    return {
        type: 'comm__namedPage',
        attributes: {
            name: objectType === 'ServiceAppointment' ? 'Oppdragsdetaljer__c' : 'Tjenesteressursdetaljer__c'
        },
        state: { c__recordId: recordId }
    };
}

export default class Hot_search extends NavigationMixin(LightningElement) {
    @api label = 'Søk';
    @api description = '';
    @api placeholder = '';
    @api name = '';
    @api variant = 'primary';
    @api size = 'medium';
    @api disabled = false;
    @api error = '';
    @api clearButtonLabel = 'Tøm feltet';
    @api searchButtonLabel = 'Søk';
    @api searchButtonText = '';
    @api recordSearch = false;

    magnifyingGlassIcon = icons + '/Interface/MagnifyingGlass.svg';
    sparklesIcon = icons + '/Nature_and_animals/Sparkles.svg';
    filterChips = SEARCH_FILTERS.map((filter) => ({ ...filter }));
    categories = [];
    resultsOpen = false;
    showSearchTips = false;
    isLoading = false;
    searchError = '';
    searchTimer;
    requestId = 0;
    searchedValue = '';
    pageScrollLock;
    connectedCallback() {
        if (!this.recordSearch) {
            return;
        }
        try {
            const stored = sessionStorage.getItem(STORAGE_KEY);
            if (stored) {
                const state = JSON.parse(stored);
                this.value = state.value;
                this.filterChips = SEARCH_FILTERS.map((filter) => ({
                    ...filter,
                    selected: state.selectedObjectTypes.includes(filter.value)
                }));
                this.categories = state.categories.map((category) => ({
                    ...category,
                    records: category.records.map((record) => formatResultRecord(record, category))
                }));
                this.searchedValue = state.searchedValue;
            }
        } catch (error) {
            console.error('Error restoring search:', error);
        }
    }

    persistSearch() {
        if (!this.recordSearch) {
            return;
        }
        try {
            sessionStorage.setItem(
                STORAGE_KEY,
                JSON.stringify({
                    value: this.value,
                    selectedObjectTypes: this.selectedObjectTypes,
                    categories: this.categories,
                    searchedValue: this.searchedValue
                })
            );
        } catch (error) {
            console.error('Error saving search:', error);
        }
    }

    disconnectedCallback() {
        this.persistSearch();
        this.closeResults();
    }

    renderedCallback() {
        const dialog = this.template.querySelector('dialog');
        if (this.resultsOpen && dialog && !dialog.open) {
            dialog.showModal();
            const element = document.scrollingElement || document.documentElement;
            this.pageScrollLock = {
                element,
                overflow: element.style.getPropertyValue('overflow'),
                priority: element.style.getPropertyPriority('overflow')
            };
            element.style.setProperty('overflow', 'hidden', 'important');
            this.template.querySelector('.modal-search-input').focus();
        }
    }

    unlockPageScroll() {
        if (this.pageScrollLock) {
            const { element, overflow, priority } = this.pageScrollLock;
            if (overflow) {
                element.style.setProperty('overflow', overflow, priority);
            } else {
                element.style.removeProperty('overflow');
            }
            this.pageScrollLock = undefined;
        }
    }

    get visibleCategories() {
        return this.categories
            .filter((category) => category.records.length > 0)
            .map((category) => ({
                ...category,
                loadMoreLabel: `Vis flere ${RESULT_COUNT_LABELS[category.objectType].plural}`
            }));
    }

    get resultSummaries() {
        return this.visibleCategories.map((category) => {
            const labels = RESULT_COUNT_LABELS[category.objectType];
            const label = category.totalCount === 1 ? labels.singular : labels.plural;
            return { key: category.objectType, text: `Fant ${category.totalCount} ${label}` };
        });
    }

    get hasResultSummaries() {
        return this.resultSummaries.length > 0;
    }

    get selectedObjectTypes() {
        return this.filterChips.filter((filter) => filter.selected).map((filter) => filter.value);
    }

    handleFilterToggle(event) {
        const value = event.detail.chip.value;
        this.filterChips = this.filterChips.map((filter) =>
            filter.value === value ? { ...filter, selected: !filter.selected } : filter
        );
        clearTimeout(this.searchTimer);
        this.requestId += 1;
        this.isLoading = false;
        this.categories = [];
        this.searchError = '';
        this.searchedValue = '';
        this.persistSearch();
        this.loadResults();
    }

    get hasNoResults() {
        return (
            Boolean(this.searchedValue) && !this.isLoading && !this.searchError && this.visibleCategories.length === 0
        );
    }

    get hasSearchTerm() {
        return this.value.trim().length >= 3;
    }

    get searchTipsButtonLabel() {
        return this.showSearchTips ? 'Skjul søketips' : 'Vis søketips';
    }

    handleSearchTipsToggle() {
        this.showSearchTips = !this.showSearchTips;
    }

    @api
    closeResults() {
        clearTimeout(this.searchTimer);
        this.requestId += 1;
        this.isLoading = false;
        this.resultsOpen = false;
        this.showSearchTips = false;
        this.unlockPageScroll();
        this.persistSearch();
        const dialog = this.template.querySelector('dialog');
        if (dialog?.open) {
            dialog.close();
            if (this.isConnected) {
                this.focus();
            }
        }
    }

    handleSearchFocus() {
        if (this.recordSearch && !this.disabled && !this.resultsOpen) {
            this.resultsOpen = true;
            this.dispatchEvent(new CustomEvent('resultsopen'));
            if (this.hasSearchTerm && (this.searchedValue !== this.value.trim() || this.categories.length === 0)) {
                this.loadResults();
            }
        }
    }

    handleDialogCancel(event) {
        event.preventDefault();
        this.closeResults();
    }

    handleDialogClick(event) {
        const dialog = event.currentTarget;
        if (event.target !== dialog) {
            return;
        }
        const bounds = dialog.getBoundingClientRect();
        if (
            event.clientX < bounds.left ||
            event.clientX > bounds.right ||
            event.clientY < bounds.top ||
            event.clientY > bounds.bottom
        ) {
            this.closeResults();
        }
    }

    handleModalClose() {
        this.closeResults();
    }

    resetSearchResults() {
        clearTimeout(this.searchTimer);
        this.requestId += 1;
        this.isLoading = false;
        this.categories = [];
        this.searchError = '';
        this.searchedValue = '';
        this.persistSearch();
    }

    async loadResults(objectType = null, afterId = null) {
        const searchTerm = this.value.trim();
        if (!this.hasSearchTerm || this.disabled || !this.recordSearch) {
            return;
        }
        const requestId = ++this.requestId;
        const selectedTypes = this.selectedObjectTypes;
        const objectTypes = objectType
            ? [objectType]
            : selectedTypes.length
              ? selectedTypes
              : SEARCH_FILTERS.map((filter) => filter.value);
        this.resultsOpen = true;
        this.isLoading = true;
        this.searchError = '';
        this.dispatchEvent(new CustomEvent('resultsopen'));
        try {
            const categories = await searchRecords({ searchTerm, objectTypes, afterId });
            if (requestId !== this.requestId) {
                return;
            }
            const mapped = await Promise.all(
                categories.map(async (category) => ({
                    ...category,
                    records: await Promise.all(
                        category.records.map(async (record) => ({
                            ...formatResultRecord(record, category),
                            url: await this[NavigationMixin.GenerateUrl](
                                resultPageReference(category.objectType, record.id)
                            )
                        }))
                    )
                }))
            );
            if (requestId !== this.requestId) {
                return;
            }
            this.searchedValue = searchTerm;
            if (objectType) {
                this.categories = this.categories.map((category) => {
                    const next = mapped.find((item) => item.objectType === category.objectType);
                    return next ? { ...next, records: [...category.records, ...next.records] } : category;
                });
            } else {
                this.categories = mapped;
            }
            this.persistSearch();
        } catch (error) {
            if (requestId === this.requestId) {
                console.error('Error searching records:', error);
                this.searchError = 'Kunne ikke hente søkeresultater. Prøv igjen.';
            }
        } finally {
            if (requestId === this.requestId) {
                this.isLoading = false;
            }
        }
    }

    handleLoadMore(event) {
        const category = this.categories.find((item) => item.objectType === event.currentTarget.dataset.objectType);
        this.loadResults(category.objectType, category.nextId);
    }

    handleResultClick(event) {
        this.persistSearch();
        if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || event.button > 0) {
            return;
        }
        const { recordId, objectType } = event.currentTarget.dataset;
        this.closeResults();
        this.dispatchEvent(new CustomEvent('resultselect', { detail: { recordId, objectType } }));
    }

    _value = '';
    _hideLabel = true;
    _clearButton = true;

    @api
    get hideLabel() {
        return this._hideLabel;
    }

    set hideLabel(value) {
        this._hideLabel = value === true || value === '';
    }

    @api
    get clearButton() {
        return this._clearButton;
    }

    set clearButton(value) {
        this._clearButton = value === true || value === '';
    }

    @api
    get value() {
        return this._value;
    }

    set value(value) {
        this._value = value == null ? '' : String(value);
    }

    get fieldClass() {
        return [
            'search',
            `search--${this.variant}`,
            `search--${this.size}`,
            this.disabled ? 'search--disabled' : '',
            this.error ? 'search--error' : ''
        ]
            .filter(Boolean)
            .join(' ');
    }

    get labelClass() {
        return this.hideLabel ? 'label sr-only' : 'label';
    }

    get descriptionClass() {
        return this.hideLabel ? 'description sr-only' : 'description';
    }

    get isSimple() {
        return this.variant === 'simple';
    }

    get modalSearchClass() {
        return `modal-search search--${this.variant}`;
    }

    get showClearButton() {
        return !this.recordSearch && this.showModalClearButton;
    }

    get showModalClearButton() {
        return this.clearButton && !this.disabled && this.value.length > 0;
    }

    get searchExpanded() {
        return this.recordSearch ? String(this.resultsOpen) : undefined;
    }

    get ariaInvalid() {
        return this.error ? 'true' : 'false';
    }

    get describedBy() {
        return (
            [this.description ? 'search-description' : '', this.error ? 'search-error' : '']
                .filter(Boolean)
                .join(' ') || undefined
        );
    }

    @api
    focus() {
        const input = this.resultsOpen
            ? '.modal-search-input'
            : this.recordSearch
              ? '.search-trigger'
              : '.search-input';
        this.template.querySelector(input)?.focus();
    }

    handleInput(event) {
        event.stopPropagation();
        if (this.disabled) {
            return;
        }
        this.value = event.target.value;
        this.dispatchEvent(new CustomEvent('change', { detail: { value: this.value } }));
        if (this.recordSearch) {
            this.resetSearchResults();
            if (this.hasSearchTerm) {
                this.isLoading = true;
                this.searchTimer = setTimeout(() => this.loadResults(), 1300);
            }
        }
    }

    handleNativeChange(event) {
        event.stopPropagation();
    }

    handleSearch() {
        if (!this.disabled) {
            this.dispatchEvent(new CustomEvent('search', { detail: { value: this.value } }));
            if (this.recordSearch) {
                this.resultsOpen = true;
                this.dispatchEvent(new CustomEvent('resultsopen'));
                this.resetSearchResults();
                this.loadResults();
            }
        }
    }

    handleClear(event) {
        event.stopPropagation();
        this.clear('Click');
    }

    handleKeyDown(event) {
        if (this.disabled || event.isComposing) {
            return;
        }
        if (event.key === 'Escape') {
            if (this.recordSearch && this.resultsOpen) {
                event.preventDefault();
                this.closeResults();
            } else if (this.value) {
                event.preventDefault();
                this.clear('Escape');
            }
        } else if (event.key === 'Enter' && event.target.tagName === 'INPUT') {
            event.preventDefault();
            this.handleSearch();
        }
    }

    clear(trigger) {
        if (this.disabled) {
            return;
        }
        this.value = '';
        this.resetSearchResults();
        const input = this.resultsOpen ? '.modal-search-input' : '.search-input';
        const field = this.template.querySelector(input);
        if (field) {
            field.value = '';
        }
        this.dispatchEvent(new CustomEvent('clear', { detail: { trigger } }));
        this.dispatchEvent(new CustomEvent('change', { detail: { value: '' } }));
        this.focus();
    }
}
