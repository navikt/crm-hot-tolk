import { LightningElement, wire, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import getCurrentUserServiceResource from '@salesforce/apex/HOT_TLUserInformationController.getCurrentUserServiceResource';
import getReservedServiceAppointments from '@salesforce/apex/HOT_TjenesteleverandorListController.getReservedServiceAppointments';
import icons from '@salesforce/resourceUrl/ikoner';

import { columns, mobileColumns } from './columns';
import { formatRecord } from 'c/datetimeFormatterNorwegianTime';
import { getDayOfWeek } from 'c/hot_commonUtils';
import { filterRecords, restoreFilters } from 'c/hot_tjenesteleverandorFilters';

const FILTER_STORAGE_KEY = 'tjenesteleverandorReservedFilters';

const LIST_REFRESH_KEY = 'tjenesteleverandorReservedListRefresh';


export default class HotServiceProviderSaReservedList extends NavigationMixin(LightningElement) {
    @api recordId;

    preferredRegions = new Set();
    _showOnlyPreferredRegions = false;
    hasLoadedAppointments = false;
    hasLoadedPreferences = false;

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

    @wire(getCurrentUserServiceResource)
    wiredServiceResource({ data, error }) {
        if (data !== undefined) {
            this.preferredRegions = new Set((data?.HOT_PreferredRegions__c || '').split(';').filter(Boolean));
            this.hasLoadedPreferences = true;
            this.applyCurrentFilters();
        } else if (error) {
            this.dispatchEvent(new CustomEvent('preferredregionerror'));
        }
    }

    exitCrossIcon = icons + '/Close/Close.svg';
    dataLoader = true;
    allRecords = [];
    records = [];
    filters = [];
    columns = [];
    error;
    hasRefreshedEmptyResult = false;
    hasVerifiedEmptyResult = false;
    isEmptyResultRefreshPending = false;
    isRefreshPending = false
    checkedServiceAppointments = [];
    activeModal = undefined;
    
    transferRecordIds = [];
    transferInputVariables = [];
    
    assignRecordIds = [];
    assignmentInputVariables = [];
    
    modalError;
    modalFeedback;
    
    wiredReservedAppointments;
    showServiceAppointmentDetailsModal = false;
    serviceAppointment;
    selectedRecordId;
    pageScrollLock;

    renderedCallback() {
        this.syncModalState();        
    }

    syncModalState() {
        if (this.activeModal || this.showServiceAppointmentDetailsModal) {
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

        const dialog = this.template.querySelector(`[data-id="bulk-action-dialog"]`);
        if (dialog && this.activeModal && !dialog.open) dialog.showModal();
    }

    disconnectedCallback() {
        window.removeEventListener('popstate', this.handlePageActivation);
        window.removeEventListener('pageshow', this.handlePageActivation);
        document.removeEventListener('visibilitychange', this.handleVisibilityChange); 
         
        this.unlockPageScroll();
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

    datetimeFields = [
        { name: 'StartAndEndDate', type: 'datetimeinterval', start: 'EarliestStartTime', end: 'DueDate' },
        { name: 'HOT_DeadlineDate__c', type: 'date' },
        { name: 'HOT_ReleaseDate__c', type: 'date', newName: 'ReleaseDate' }
    ];

    connectedCallback() {
        window.addEventListener('popstate', this.handlePageActivation);
        window.addEventListener('pageshow', this.handlePageActivation);
        document.addEventListener('visibilitychange', this.handleVisibilityChange);
        
        this.filters = restoreFilters(FILTER_STORAGE_KEY);
        this.columns = window.screen.width > 576 ? columns : mobileColumns;
        this.sendFilters();
        void this.refreshIfRequested();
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
        return !this.dataLoader && this.hasVerifiedEmptyResult && this.allRecords.length === 0;
    }

    get noFilteredRecordsResult() {
        return !this.dataLoader && this.allRecords.length > 0 && this.records.length === 0;
    }

    get selectedRecords() {
        return this.checkedServiceAppointments.length > 0;
    }

    get isTransferDisabled() {
        return this.checkedServiceAppointments.length === 0 || this.activeModal === 'transfer';
    }

    get isAssignDisabled() {
        return this.checkedServiceAppointments.length === 0 || this.activeModal === 'assign';
    }

    get bulkActionButtons() {
        return [
            { label: 'Overfør', action: 'transfer', disabled: this.isTransferDisabled, styling: 'secondary' },
            { label: 'Tildel', action: 'assign', disabled: this.isAssignDisabled, styling: 'primary' }
        ];
    }

    get selectedAppointmentsLabel() {
        return `${this.checkedServiceAppointments.length} oppdrag valgt`;
    }

    get isAssignModalOpen() {
        return this.activeModal === 'assign';
    }

    get isTransferModalOpen() {
        return this.activeModal === 'transfer';
    }

    get modalHeader() {
        switch (this.activeModal){
            case 'transfer':
                return 'Overfør oppdrag til annen formidler';
            case 'assign':
                return 'Tildel oppdrag til tolk';
        }
    }

    @wire(getReservedServiceAppointments)
    wiredReservedServiceAppointments(result) {
        this.wiredReservedAppointments = result;
        if (result.data) {
            this.allRecords = result.data.map((record) => {
                const formattedRecord = formatRecord({ ...record }, this.datetimeFields);
                return {
                    ...formattedRecord,
                    HOT_ServiceAppointmentNumber__c: record.AppointmentNumber,
                    startAndEndDateWeekday: formattedRecord.StartAndEndDate,
                    weekday: getDayOfWeek(record.EarliestStartTime),
                    isOtherProvider: record.HOT_IsOtherEconomicProvicer__c ? 'Ja' : 'Nei'
                };
            });
            this.hasLoadedAppointments = true;
            this.applyCurrentFilters();
            this.error = undefined;
            this.sendFilters();

            if (this.allRecords.length === 0 && !this.hasRefreshedEmptyResult) {
                this.hasRefreshedEmptyResult = true;
                this.isEmptyResultRefreshPending = true;
                void this.refreshEmptyResult(result);
                return;
            }

            if (this.allRecords.length > 0) {
                this.hasVerifiedEmptyResult = false;
                this.dataLoader = false;
            } else if (!this.isEmptyResultRefreshPending) {
                this.hasVerifiedEmptyResult = true;
                this.dataLoader = false;
            }
            void this.refreshIfRequested();
        } else if (result.error) {
            this.error = result.error;
            this.allRecords = [];
            this.records = [];
            this.dataLoader = false;
        }
    }

    handlePageActivation = () => {
        void this.refreshIfRequested();
    };

    handleVisibilityChange = () => {
        if (document.visibilityState === 'visible') {
            void this.refreshIfRequested();
        }
    };

    async refreshEmptyResult(result) {
        try {
            await refreshApex(result);
            this.hasVerifiedEmptyResult = this.allRecords.length === 0;
        } catch (error) {
            this.error = error;
        } finally {
            this.isEmptyResultRefreshPending = false;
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
                !this.showOnlyPreferredRegions || this.preferredRegions.has(record.HOT_ServiceTerritoryDeveloperName__c)
        );
        if (event.detail?.setRecords) {
            this.filters = candidateFilters;
            sessionStorage.setItem(FILTER_STORAGE_KEY, JSON.stringify(this.filters));
            this.records = filteredRecords;
            this.reconcileCheckedRows();
        }
        return filteredRecords.length;
    }

    applyCurrentFilters() {
        this.records = filterRecords(this.allRecords, this.filters).filter(
            (record) =>
                !this.showOnlyPreferredRegions || this.preferredRegions.has(record.HOT_ServiceTerritoryDeveloperName__c)
        );
        this.reconcileCheckedRows();
    }

    handleRowChecked(event) {
        this.checkedServiceAppointments = [...event.detail.checkedRows];
        this.modalFeedback = undefined;
    }

    handleBulkAction(event) {
        switch (event.currentTarget.dataset.id) {
            case 'assign':
                this.handleAssign();
                break;
            case 'transfer':
                this.handleTransfer();
                break;
        } 
    }

    handleTransfer() {
        if (this.isTransferDisabled) {
                return;
            }
            
            this.transferRecordIds = [...this.checkedServiceAppointments];
            this.transferInputVariables = [{ name: 'recordIds', type: 'String', value: this.transferRecordIds }];
            this.modalError = undefined;
            this.modalFeedback = undefined;
            this.activeModal = 'transfer';
        }

    handleAssign() {
        if (this.isAssignDisabled) {
            return;
        }
        this.assignRecordIds = [...this.checkedServiceAppointments];
        this.assignmentInputVariables = [{ name: 'recordIds', type: 'String', value: this.assignRecordIds }];
        this.modalError = undefined;
        this.modalFeedback = undefined;
        this.activeModal = 'assign';
    }

    closeBulkActionModal(event) {
        const shouldRefresh = 
            this.activeModal &&
            (event?.type === 'close' || event?.type === 'click');
            
        this.activeModal = undefined;
        
        if (shouldRefresh) {
            sessionStorage.setItem(LIST_REFRESH_KEY, String(Date.now()));
            void this.refreshIfRequested({ background: true });
        }
        
        const dialog = this.template.querySelector('[data-id="bulk-action-dialog"]');
        if (dialog?.open) {
            dialog.close();
        }
    }

    async handleTransferStatusChange(event) {
        const { status, outputVariables } = event.detail;
        if (status === 'ERROR') {
            this.modalError = 'Overføringen kunne ikke fullføres. Lukk vinduet og prøv igjen.';
            return;
        }
        if (status !== 'FINISHED' && status !== 'FINISHED_SCREEN') {
            return;
        }
        const transferred = outputVariables?.find((variable) => variable.name === 'transferred')?.value === true;
        this.closeBulkActionModal();
        if (!transferred) {
            return;
        }
        this.checkedServiceAppointments = [];
        this.template.querySelector('c-hot_service-provider-common-table')?.unsetCheckboxes();
        this.modalFeedback = `${this.transferRecordIds.length} oppdrag overført.`;
        sessionStorage.setItem(LIST_REFRESH_KEY, String(Date.now()));
        void this.refreshIfRequested();
    }

    handleAssignmentStatusChange(event) {
    const { status, outputVariables } = event.detail;

    if (status === 'ERROR') {
        this.modalError = 'Tildelingen kunne ikke fullføres. Lukk vinduet og prøv igjen.';
        return;
    }

    if (status !== 'FINISHED' && status !== 'FINISHED_SCREEN') {
        return;
    }

    const dispatchedCount = Number(
        outputVariables?.find(({ name }) => name === 'dispatchedCount')?.value ?? 0
    );

    this.closeBulkActionModal();

    if (dispatchedCount <= 0) {
        return;
    }

    this.checkedServiceAppointments = [];
    this.template.querySelector('c-hot_freelance-common-table')?.unsetCheckboxes();
    this.modalFeedback = `${dispatchedCount} oppdrag tildelt.`;
    sessionStorage.setItem(LIST_REFRESH_KEY, String(Date.now()));
    void this.refreshIfRequested();
}

    reconcileCheckedRows() {
        if (!this.hasLoadedAppointments || (this.showOnlyPreferredRegions && !this.hasLoadedPreferences)) {
            return;
        }
        const visibleIds = new Set(this.records.map((record) => record.Id));
        this.checkedServiceAppointments = this.checkedServiceAppointments.filter((id) => visibleIds.has(id));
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
        this.showServiceAppointmentDetails();
    }

    showServiceAppointmentDetails() {
        this.showServiceAppointmentDetailsModal = true;
        setTimeout(() => {
            const dialog = this.template.querySelector('dialog[aria-label="Informasjon om oppdrag"]');
            if (dialog) {
                dialog.showModal();
                dialog.focus();
            }
        }, 0);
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
        const dialog = this.template.querySelector('dialog[aria-label="Informasjon om oppdrag"]');
        if (dialog?.open) {
            dialog.close();
        }
        this.showServiceAppointmentDetailsModal = false;
        this.serviceAppointment = undefined;
        this.selectedRecordId = undefined;
    }

    async refreshIfRequested({ background = false } = {}) {
            const marker = sessionStorage.getItem(LIST_REFRESH_KEY);
            if (!marker || !this.wiredReservedAppointments || this.isRefreshPending) {
                return;
            }
    
            this.isRefreshPending = true;
            if (!background) {
                this.dataLoader = true;
            }
            try {
                await refreshApex(this.wiredReservedAppointments);
                this.error = undefined;
                if (sessionStorage.getItem(LIST_REFRESH_KEY) === marker) {
                    sessionStorage.removeItem(LIST_REFRESH_KEY);
                }
            } catch (error) {
                this.error = error;
                this.records = [];
            } finally {
                this.isRefreshPending = false;
                if (!background) this.dataLoader = false;
            }
        }

    get status() {
        return this.serviceAppointment?.Status ?? '';
    }
}
