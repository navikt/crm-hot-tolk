import { LightningElement, wire, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import getTransferredServiceAppointments from '@salesforce/apex/HOT_TjenesteleverandorListController.getTransferredServiceAppointments';
import canAcceptAppointments from '@salesforce/customPermission/HOT_AcceptTjenesteleverandorOppdrag';
import getCurrentUserServiceResource from '@salesforce/apex/HOT_TLUserInformationController.getCurrentUserServiceResource';
import { columns, mobileColumns, inDetailsColumns } from './columns';
import icons from '@salesforce/resourceUrl/ikoner';
import { formatRecord } from 'c/datetimeFormatterNorwegianTime';
import { getDayOfWeek } from 'c/hot_commonUtils';
import { filterRecords, restoreFilters } from 'c/hot_tjenesteleverandorFilters';

const CHECKED_ROWS_STORAGE_KEY = 'tjenesteleverandorTransferredCheckedRows';
const LIST_REFRESH_KEY = 'tjenesteleverandorTransferredListRefresh';
const ACCEPTED_LIST_REFRESH_KEY = 'tjenesteleverandorAcceptedListRefresh';
const FILTER_STORAGE_KEY = 'tjenesteleverandorTransferredFilters';

export default class Hot_tjenesteleverandorSaTransferredList extends NavigationMixin(LightningElement) {
    @api recordId;

    hasLoadedAppointments = false;
    hasLoadedPreferences = false;
    preferredRegions = new Set();
    _showOnlyPreferredRegions = false;
    
    exitCrossIcon = icons + '/Close/Close.svg';
    dataLoader = true;
    allRecords = [];
    records = [];
    filters = [];
    columns = [];
    inDetailsColumns = [];
    checkedServiceAppointments = [];
    showBulkReview = false;
    bulkReviewRecords = [];
    bulkFeedback;
    error;

    showServiceAppointmentDetailsModal = false;
    serviceAppointment;
    selectedRecordId;
    isSeries = false;
    seriesRecords = [];
    pageScrollLock;

    wiredTransferredAppointments;
    isRefreshPending = false;

    handlePageActivation = () => {
        void this.refreshIfRequested();
    };

    handleVisibilityChange = () => {
        if (document.visibilityState === 'visible') {
            void this.refreshIfRequested();
        }
    };

    datetimeFields = [
        { name: 'StartAndEndDate', type: 'datetimeinterval', start: 'EarliestStartTime', end: 'DueDate' },
        {
            name: 'HOT_TjenesteleverandorDeadline__c',
            type: 'datetime'
        },
        { name: 'HOT_TjenesteleverandorTransferDate__c', type: 'datetime' }
    ];

    connectedCallback() {
        this.restoreCheckedRows();
        this.filters = restoreFilters(FILTER_STORAGE_KEY);
        // ensure columns and listeners, and notify parent about filters
        this.setColumns();
        window.addEventListener('popstate', this.handlePageActivation);
        window.addEventListener('pageshow', this.handlePageActivation);
        document.addEventListener('visibilitychange', this.handleVisibilityChange);
        this.sendFilters();
        void this.refreshIfRequested();
    }

    disconnectedCallback() {
        this.unlockPageScroll();
        this.persistCheckedRows();
        window.removeEventListener('popstate', this.handlePageActivation);
        window.removeEventListener('pageshow', this.handlePageActivation);
        document.removeEventListener('visibilitychange', this.handleVisibilityChange);
    }

    renderedCallback() {
        this.syncModalState();
    }

    syncModalState() {
        if (this.showServiceAppointmentDetailsModal) {
            if (!this.pageScrollLock) {
                const element = document.scrollingElement;
                this.pageScrollLock = {
                    element,
                    overflow: element.style.getPropertyValue('overflow'),
                    priority: element.style.getPropertyPriority('overflow')
                };
                element.style.setProperty('overflow', 'hidden', 'important');
            }
        } else {
            this.unlockPageScroll();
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

    setColumns() {
        this.columns = window.screen.width > 576 ? columns : mobileColumns;
        this.inDetailsColumns = inDetailsColumns;
    }

    @api
    get showOnlyPreferredRegions() {
        return this._showOnlyPreferredRegions;
    }

    set showOnlyPreferredRegions(value) {
        this._showOnlyPreferredRegions = value;
        
        if (this.isConnected) {
            this.applyCurrentFilters();
        }
    }

    restoreCheckedRows() {
        const storedRows = sessionStorage.getItem(CHECKED_ROWS_STORAGE_KEY);
        if (!storedRows) {
            return;
        }

        try {
            const checkedRows = JSON.parse(storedRows);
            this.checkedServiceAppointments = Array.isArray(checkedRows) ? checkedRows : [];
        } catch {
            this.checkedServiceAppointments = [];
            sessionStorage.removeItem(CHECKED_ROWS_STORAGE_KEY);
        }
    }

    persistCheckedRows() {
        sessionStorage.setItem(CHECKED_ROWS_STORAGE_KEY, JSON.stringify(this.checkedServiceAppointments));
    }

    get hasResult() {
        return !this.dataLoader && this.records.length > 0;
    }

    get personReservations() {
        return this.serviceAppointment?.HOT_Request__r?.Person__r?.HOT_Reservations__c ?? undefined;
    }

    get personLanguageAndCommunicationMethods() {
        return this.serviceAppointment?.HOT_Request__r?.Person__r?.HOT_LanguageAndCommunicationMethods__c ?? undefined;
    }

    get hasPersonInfo() {
        return Boolean(this.personReservations || this.personLanguageAndCommunicationMethods);
    }

    get noServiceAppointmentsResult() {
        return !this.dataLoader && this.allRecords.length === 0;
    }

    get noFilteredRecordsResult() {
        return !this.dataLoader && this.allRecords.length > 0 && this.records.length === 0;
    }

    get selectedRecords() {
        return this.checkedServiceAppointments.length > 0;
    }

    get selectedAppointmentCount() {
        return this.checkedServiceAppointments.length;
    }

    get selectedAppointmentsLabel() {
        return `${this.selectedAppointmentCount} oppdrag valgt`;
    }

    get canShowBulkAcceptance() {
        return Boolean(canAcceptAppointments);
    }

    get isBulkResponseDisabled() {
        return !canAcceptAppointments || this.selectedAppointmentCount === 0;
    }

    get bulkAcceptButtonLabel() {
        return this.selectedAppointmentCount === 0
            ? 'Bekreft valgte oppdrag'
            : `Bekreft valgte (${this.selectedAppointmentCount})`;
    }

    get bulkAcceptButtonAriaLabel() {
        return this.selectedAppointmentCount === 0
            ? 'Velg oppdrag før du bekrefter'
            : `Gå til bekreftelse for å bekrefte ${this.selectedAppointmentCount} valgte oppdrag`;
    }

    @wire(getTransferredServiceAppointments)
    wiredTransferredServiceAppointments(result) {
        this.wiredTransferredAppointments = result;

        if (result.data) {
            this.allRecords = result.data.map((record) => {
                const formattedRecord = formatRecord({ ...record }, this.datetimeFields);
                return {
                    ...formattedRecord,
                    HOT_ServiceAppointmentNumber__c: record.AppointmentNumber,
                    startAndEndDateWeekday: formattedRecord.StartAndEndDate,
                    weekday: getDayOfWeek(record.EarliestStartTime)
                };
            });
            this.hasLoadedAppointments = true;
            this.applyCurrentFilters();
            this.error = undefined;
            this.dataLoader = false;
            this.sendFilters();
            void this.refreshIfRequested();
        } else if (result.error) {
            this.error = result.error;
            this.allRecords = [];
            this.records = [];
            this.dataLoader = false;
        }
    }

    @wire(getCurrentUserServiceResource)
    wiredServiceResource({ data, error }) {
        if (data) {
            this.preferredRegions = new Set(
                (data.HOT_PreferredRegions__c || '').split(';').filter(Boolean)
            );
            this.hasLoadedPreferences = true;
            this.applyCurrentFilters();
        } else if (error) {
            this.dispatchEvent(new CustomEvent('preferredregionerror'));
        }
    }

    // Keep both behaviours: on-demand refresh and parent-driven filtering
    async refreshIfRequested() {
        const marker = sessionStorage.getItem(LIST_REFRESH_KEY);
        if (!marker || !this.wiredTransferredAppointments || this.isRefreshPending) {
            return;
        }

        this.isRefreshPending = true;
        this.dataLoader = true;
        try {
            await refreshApex(this.wiredTransferredAppointments);
            this.error = undefined;
            if (sessionStorage.getItem(LIST_REFRESH_KEY) === marker) {
                sessionStorage.removeItem(LIST_REFRESH_KEY);
            }
        } catch (error) {
            this.error = error;
        } finally {
            this.isRefreshPending = false;
            this.dataLoader = false;
        }
    }

    sendFilters() {
        this.dispatchEvent(new CustomEvent('sendfilters', { detail: this.filters }));
    }

    @api
    applyFilter(event) {
        const candidateFilters = Array.isArray(event.detail?.filterArray) ? event.detail.filterArray : this.filters;

        const filteredRecords = filterRecords(this.allRecords, candidateFilters).filter(
            (record) =>
                !this.showOnlyPreferredRegions ||
                this.preferredRegions.has(record.HOT_ServiceTerritoryDeveloperName__c)
        );

        if (event.detail?.setRecords) {
            this.filters = candidateFilters;

            sessionStorage.setItem(
                FILTER_STORAGE_KEY, 
                JSON.stringify(this.filters)
            );

            this.records = filteredRecords
            this.reconcileCheckedRows();
        }
        return filteredRecords.length;
    }

    applyCurrentFilters() {
        this.records = filterRecords(this.allRecords, this.filters).filter(
            (record) =>
                !this.showOnlyPreferredRegions ||
                this.preferredRegions.has(record.HOT_ServiceTerritoryDeveloperName__c)
        );
        this.reconcileCheckedRows();
    }

    reconcileCheckedRows() {
        if (
            !this.hasLoadedAppointments ||
            (this.showOnlyPreferredRegions && !this.hasLoadedPreferences)
        ) {
            return;
        }   

        const visibleRecordIds = new Set(this.records.map((record) => record.Id));
        this.checkedServiceAppointments = this.checkedServiceAppointments.filter((recordId) =>
            visibleRecordIds.has(recordId)
        );
        this.persistCheckedRows();
    }

    goToRecordDetails(event) {
        const selectedRecord = this.records.find((record) => record.Id === event.detail.Id);
        if (!selectedRecord) {
            return;
        }

        this.selectedRecordId = selectedRecord.Id;
        this.serviceAppointment = {
            ...selectedRecord,
            weekday: getDayOfWeek(selectedRecord.EarliestStartTime)
        };
        const isSeriesAppointment = selectedRecord.HOT_IsSerieoppdrag__c === true;
        this.seriesRecords =
            isSeriesAppointment && selectedRecord.HOT_Request__c
                ? this.records.filter(
                      (record) =>
                          record.HOT_IsSerieoppdrag__c === true &&
                          record.HOT_Request__c === selectedRecord.HOT_Request__c
                  )
                : [selectedRecord];
        this.isSeries = isSeriesAppointment && this.seriesRecords.length > 1;
        this.showServiceAppointmentDetails();
    }

    showServiceAppointmentDetails() {
        this.showServiceAppointmentDetailsModal = true;
        setTimeout(() => {
            const dialog = this.template.querySelector('dialog');
            if (dialog) {
                dialog.showModal();
                dialog.focus();
            }
        }, 0);
    }

    handleRowChecked(event) {
        this.checkedServiceAppointments = [...event.detail.checkedRows];
        this.bulkFeedback = undefined;
        this.persistCheckedRows();
    }

    handleStartBulkAcceptReview() {
        if (this.isBulkResponseDisabled) {
            return;
        }

        const checkedIds = new Set(this.checkedServiceAppointments);
        this.bulkReviewRecords = this.records.filter((record) => checkedIds.has(record.Id));
        this.showBulkReview = this.bulkReviewRecords.length > 0;
    }

    handleCancelBulkReview() {
        this.showBulkReview = false;
        this.bulkReviewRecords = [];
    }

    async handleBulkResponseComplete(event) {
        const results = event.detail?.results || [];
        const succeeded = results.filter((result) => result.success);
        const failed = results.filter((result) => !result.success);

        this.showBulkReview = false;
        this.bulkReviewRecords = [];
        if (results.length > 0) {
            this.checkedServiceAppointments = failed.map((result) => result.recordId);
        }
        this.persistCheckedRows();

        if (succeeded.length > 0) {
            const marker = String(Date.now());
            sessionStorage.setItem(LIST_REFRESH_KEY, marker);
            sessionStorage.setItem(ACCEPTED_LIST_REFRESH_KEY, marker);
        }

        if (results.length === 0) {
            this.bulkFeedback = { type: 'error', message: 'Ingen av de valgte oppdragene kunne bekreftes.' };
        } else if (failed.length === 0) {
            this.bulkFeedback = { type: 'success', message: `${succeeded.length} oppdrag ble bekreftet.` };
        } else if (succeeded.length > 0) {
            this.bulkFeedback = {
                type: 'error',
                message: `${succeeded.length} oppdrag ble bekreftet. ${failed.length} kunne ikke bekreftes og er fortsatt valgt.`
            };
        } else {
            this.bulkFeedback = {
                type: 'error',
                message: failed[0]?.message || 'Ingen av de valgte oppdragene kunne bekreftes.'
            };
        }

        if (succeeded.length > 0) {
            await this.refreshIfRequested();
        } else if (this.wiredTransferredAppointments) {
            try {
                await refreshApex(this.wiredTransferredAppointments);
                this.error = undefined;
            } catch (error) {
                this.error = error;
            }
        }
    }

    handleViewMoreInfo() {
        const appointmentId = this.selectedRecordId || this.recordId;
        if (!appointmentId) {
            return;
        }

        this.closeModal();
        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: {
                name: 'Oppdragsdetaljer__c'
            },
            state: {
                c__recordId: appointmentId,
                c__backTo: 'appointmentList'
            }
        });
    }

    closeModal() {
        const dialog = this.template.querySelector('dialog');
        if (dialog?.open) {
            dialog.close();
        }
        this.showServiceAppointmentDetailsModal = false;
        this.serviceAppointment = undefined;
        this.selectedRecordId = undefined;
        this.isSeries = false;
        this.seriesRecords = [];
    }
}
