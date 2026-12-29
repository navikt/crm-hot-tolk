import { LightningElement, api, wire } from 'lwc';
import getServiceAppointmentHistory from '@salesforce/apex/HOT_ServiceAppointmentHistoryController.getServiceAppointmentHistory';
import getHistoricallyAssignedResources from '@salesforce/apex/HOT_ServiceAppointmentHistoryController.getHistoricallyAssignedResources';
import { formatDatetime } from 'c/datetimeFormatterNorwegianTime';

const HISTORY_TAB = {
    id: 'history',
    label: 'Oppdragshistorikk',
    columns: [
        { name: 'date', label: 'Dato' },
        { name: 'user', label: 'Hvem' },
        { name: 'field', label: 'Felt' },
        { name: 'oldValue', label: 'Opprinnelig verdi' },
        { name: 'newValue', label: 'Ny verdi' }
    ].map((column) => ({ type: 'String', ...column })),
    loadingLabel: 'Laster oppdragshistorikk',
    emptyMessage: 'Det finnes ingen oppdragshistorikk.',
    errorMessage: 'Kunne ikke hente oppdragshistorikken. Prøv å laste siden på nytt.'
};
const RESOURCES_TAB = {
    id: 'resources',
    label: 'Historisk tildelte ressurser',
    columns: [
        { name: 'name', label: 'Historikk-ID' },
        { name: 'resourceName', label: 'Tjenesteressurs' },
        { name: 'Status', label: 'Status', type: 'Status', fallbackBadgeClass: 'badge-blue' },
        { name: 'statusComment', label: 'Statuskommentar' },
        { name: 'date', label: 'Opprettet dato' }
    ].map((column) => ({ type: 'String', ...column })),
    loadingLabel: 'Laster historisk tildelte ressurser',
    emptyMessage: 'Det finnes ingen historisk tildelte ressurser.',
    errorMessage: 'Kunne ikke hente historisk tildelte ressurser. Prøv å laste siden på nytt.'
};
const TABS = [HISTORY_TAB, RESOURCES_TAB];

function formatValue(value) {
    if (typeof value === 'boolean') {
        return value ? 'Ja' : 'Nei';
    }
    return value == null ? '—' : String(value);
}

export default class hot_ServiceAppointmentHistory extends LightningElement {
    records;
    error;
    appointmentId;
    resourceRecords;
    resourceError;
    resourceAppointmentId;
    activeTabId = HISTORY_TAB.id;

    @api
    get recordId() {
        return this.appointmentId;
    }

    set recordId(value) {
        const appointmentId = value || undefined;
        if (appointmentId !== this.appointmentId) {
            this.records = undefined;
            this.error = undefined;
            this.resourceRecords = undefined;
            this.resourceError = undefined;
            this.resourceAppointmentId = undefined;
            this.activeTabId = HISTORY_TAB.id;
            this.appointmentId = appointmentId;
        }
    }

    @wire(getServiceAppointmentHistory, { serviceAppointmentId: '$appointmentId' })
    wiredHistory({ data, error }) {
        this.error = error;
        this.records = data?.map((entry) => ({
            Id: entry.id,
            date: formatDatetime(entry.createdDate),
            field: entry.fieldLabel,
            user: 'Nav',
            oldValue: formatValue(entry.oldValue),
            newValue: formatValue(entry.newValue)
        }));
    }

    @wire(getHistoricallyAssignedResources, { serviceAppointmentId: '$resourceAppointmentId' })
    wiredResources({ data, error }) {
        if (!this.resourceAppointmentId) {
            return;
        }

        this.resourceError = error;
        this.resourceRecords = data?.map((entry) => ({
            Id: entry.id,
            name: entry.name,
            resourceName: formatValue(entry.resourceName),
            Status: entry.status,
            statusComment: formatValue(entry.statusComment),
            date: formatDatetime(entry.createdDate)
        }));
    }

    get tabList() {
        return TABS.map((tab) => {
            const selected = tab.id === this.activeTabId;
            const isResourcesTab = tab.id === RESOURCES_TAB.id;
            const records = isResourcesTab ? this.resourceRecords : this.records;
            const hasError = Boolean(isResourcesTab ? this.resourceError : this.error);
            const requestId = isResourcesTab ? this.resourceAppointmentId : this.appointmentId;

            return {
                ...tab,
                records,
                hasError,
                hasRecords: records?.length > 0,
                empty: records?.length === 0,
                loading: Boolean(requestId) && records === undefined && !hasError,
                selected,
                hidden: !selected,
                ariaSelected: String(selected),
                tabIndex: selected ? 0 : -1,
                buttonId: `history-tab-${tab.id}`,
                panelId: `history-panel-${tab.id}`
            };
        });
    }

    selectTab(tabId) {
        this.activeTabId = tabId;
        if (tabId === RESOURCES_TAB.id && this.resourceAppointmentId === undefined) {
            this.resourceAppointmentId = this.appointmentId;
        }
    }

    handleTabClick(event) {
        this.selectTab(event.currentTarget.dataset.tabId);
    }

    handleTabKeydown(event) {
        const { key } = event;
        if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(key)) {
            return;
        }

        const tabs = [...event.currentTarget.querySelectorAll('button')];
        const currentIndex = tabs.indexOf(event.target);
        const offset = key === 'ArrowRight' ? 1 : -1;
        const nextIndex =
            key === 'Home' ? 0 : key === 'End' ? tabs.length - 1 : (currentIndex + offset + tabs.length) % tabs.length;
        const nextTab = tabs[nextIndex];

        event.preventDefault();
        this.selectTab(nextTab.dataset.tabId);
        nextTab.focus();
    }
}
