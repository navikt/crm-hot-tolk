import { LightningElement, wire } from 'lwc';
import getSRDetails from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceDetails';
import getServiceResourceSkills from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceSkills';
import getServiceResourceAppointments from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceAppointments';
import { formatDatetime } from 'c/datetimeFormatterNorwegianTime';
import { NavigationMixin, CurrentPageReference } from 'lightning/navigation';
import { columns } from './columns';

const APPOINTMENT_STATUS_LABELS = {
    Scheduled: 'Reservert',
    Dispatched: 'Tildelt',
    Completed: 'Dekket'
};

const APPOINTMENT_NUMBER_COLUMNS = [columns[0]];
const ABSENCE_COLUMNS = [
    { name: 'start', label: 'Starttid' },
    { name: 'end', label: 'Slutttid' }
];

const TAB_LIST = [
    {
        id: 'appointments',
        label: 'Oppdrag',
        columns,
        detailsPage: 'Oppdragsdetaljer__c',
        emptyBannerTitle: 'Ingen oppdrag å vise.'
    },
    {
        id: 'wageClaims',
        label: 'Rett på honorar',
        columns: APPOINTMENT_NUMBER_COLUMNS,
        records: [],
        emptyBannerTitle: 'Finner ikke rett på honorar'
    },
    {
        id: 'interestedAppointments',
        label: 'Interesserte ressurser',
        columns: APPOINTMENT_NUMBER_COLUMNS,
        records: [],
        emptyBannerTitle: 'Ingen interessert ressurs å vise.'
    },
    {
        id: 'historicalAssignments',
        label: 'Historisk tildelte ressurser',
        columns: APPOINTMENT_NUMBER_COLUMNS,
        records: [],
        emptyBannerTitle: 'Ingen historiske tildelinger å vise.'
    },
    { id: 'absences', label: 'Fravær', columns: ABSENCE_COLUMNS, records: [], emptyBannerTitle: 'Ingen fravær å vise.' }
];

const RESOURCE_FIELDS = [
    { field: 'Name', label: 'Navn' },
    { field: 'IsActive', label: 'Aktiv', boolean: true },
    { field: 'HOT_Skilled__c', label: 'Faglært', boolean: true },
    { field: 'HOT_ServiceTerritory__r', label: 'Ressursens tjenesteområde', lookup: true },
    { field: 'HOT_NotificationChannel__c', label: 'Varslingskanal' },
    { field: 'Description', label: 'Beskrivelse' },
    { field: 'HOT_MoreInformation__c', label: 'Mer informasjon' }
];

const CONTACT_FIELDS = [
    { field: 'HOT_Address__c', label: 'Adresse' },
    { field: 'HOT_Email__c', label: 'E-post' },
    { field: 'HOT_MobilePhone__c', label: 'Mobilnummer' },
    { field: 'HOT_MobileDevice__c', label: 'Mobil enhet' }
];

const TAG_DEFINITIONS = [
    { id: 'Tromso', label: 'Troms og Finnmark' },
    { id: 'Nordland', label: 'Nordland' },
    { id: 'More_og_Romsdal', label: 'Møre og Romsdal' },
    { id: 'Vest_Viken', label: 'Vest-Viken' },
    { id: 'Oslo', label: 'Oslo' },
    { id: 'Rogaland', label: 'Rogaland' },
    { id: 'Trondelag', label: 'Trøndelag' },
    { id: 'Vestland', label: 'Vestland' },
    { id: 'Innlandet', label: 'Innlandet' },
    { id: 'Ost_Viken', label: 'Øst-Viken' },
    { id: 'Vestfold_og_Telemark', label: 'Vestfold og Telemark' },
    { id: 'Agder', label: 'Agder' }
];

export default class Hot_serviceProviderServiceResourceDetails extends NavigationMixin(LightningElement) {
    routeRecordId;
    serviceAppointmentId;
    recordData;
    qualifications;
    appointments;
    hasAppointmentsError = false;
    activeTabId = TAB_LIST[0].id;

    isLoading = true;
    hasError = false;

    @wire(CurrentPageReference)
    handlePageReference(pageReference) {
        if (!pageReference) {
            return;
        }

        const isDetailsPage =
            pageReference.type === 'comm__namedPage' && pageReference.attributes?.name === 'Tjenesteressursdetaljer__c';

        if (!isDetailsPage) {
            this.hasError = false;
            return;
        }

        this.serviceAppointmentId = pageReference.state?.c__serviceAppointmentId;
        const recordId = pageReference.state?.c__recordId;
        if (recordId !== this.routeRecordId || !recordId) {
            this.recordData = undefined;
            this.appointments = undefined;
            this.hasAppointmentsError = false;
            this.activeTabId = TAB_LIST[0].id;
            this.hasError = !recordId;
            this.isLoading = Boolean(recordId);
            this.routeRecordId = recordId;
        }
    }

    @wire(getSRDetails, { recordId: '$recordId' })
    wiredRecord({ data, error }) {
        if (data) {
            this.recordData = data;
            this.hasError = false;
            this.isLoading = false;
        } else if (error) {
            this.recordData = undefined;
            this.hasError = true;
            this.isLoading = false;
        }
    }

    // So-called qualifications live in the ServiceResourceSkill sObject
    @wire(getServiceResourceSkills, { resourceId: '$recordId' })
    wiredServiceResourceSkills({ data, error }) {
        if (data) {
            this.qualifications = data.map((qualification) => ({
                Id: qualification.Id,
                label: qualification.Skill.MasterLabel
            }));
            this.hasError = false;
            this.isLoading = false;
        } else if (error) {
            this.qualifications = undefined;
            this.hasError = true;
            this.isLoading = false;
        }
    }

    @wire(getServiceResourceAppointments, { resourceId: '$appointmentsResourceId' })
    wiredAppointments({ data, error }) {
        if (data) {
            this.appointments = data.map((appointment) => ({
                ...appointment,
                Status: APPOINTMENT_STATUS_LABELS[appointment.Status] ?? appointment.Status,
                earliestStartPermitted: appointment.EarliestStartTime
                    ? formatDatetime(appointment.EarliestStartTime)
                    : '—',
                dueDate: appointment.DueDate ? formatDatetime(appointment.DueDate) : '—'
            }));
            this.hasAppointmentsError = false;
        } else if (error) {
            this.appointments = undefined;
            this.hasAppointmentsError = true;
        }
    }

    get appointmentsResourceId() {
        return this.recordData?.Id;
    }

    get tabList() {
        return TAB_LIST.map((tab) => {
            const selected = tab.id === this.activeTabId;
            const isAppointmentsTab = tab.id === 'appointments';
            const records = isAppointmentsTab ? this.appointments : tab.records;
            const hasError = isAppointmentsTab && this.hasAppointmentsError;

            return {
                ...tab,
                records,
                loading: isAppointmentsTab && records === undefined && !hasError,
                errorMessage: hasError ? 'Kunne ikke laste oppdrag.' : undefined,
                showEmptyBanner: records?.length === 0,
                selected,
                hidden: !selected,
                ariaSelected: String(selected),
                tabIndex: selected ? 0 : -1,
                buttonId: `appointment-tab-${tab.id}`,
                panelId: `appointment-panel-${tab.id}`
            };
        });
    }

    handleTabClick(event) {
        this.activeTabId = event.currentTarget.dataset.tabId;
    }

    handleTabKeydown(event) {
        const { key } = event;
        if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(key)) {
            return;
        }

        const tabs = [...event.currentTarget.querySelectorAll('button')];
        const currentIndex = tabs.indexOf(event.target);
        const lastIndex = tabs.length - 1;
        let nextIndex;
        if (key === 'Home') {
            nextIndex = 0;
        } else if (key === 'End') {
            nextIndex = lastIndex;
        } else {
            const offset = key === 'ArrowRight' ? 1 : -1;
            nextIndex = (currentIndex + offset + tabs.length) % tabs.length;
        }

        event.preventDefault();
        const nextTab = tabs[nextIndex];
        this.activeTabId = nextTab.dataset.tabId;
        nextTab.focus();
    }

    handleTableRowClick({ currentTarget, detail }) {
        const name = currentTarget.dataset.detailsPage;
        if (name) {
            this[NavigationMixin.Navigate]({
                type: 'comm__namedPage',
                attributes: { name },
                state: { c__recordId: detail.Id }
            });
        }
    }

    get recordId() {
        return this.routeRecordId;
    }

    get hasRecordData() {
        return Boolean(this.recordData) && !this.hasError && !this.isLoading;
    }

    get resourceFields() {
        return this.formatFields(RESOURCE_FIELDS);
    }

    get contactFields() {
        return this.formatFields(CONTACT_FIELDS);
    }

    get hasQualifications() {
        return Boolean(this.activeQualifications);
    }

    get activeQualifications() {
        return this.qualifications?.filter((q) => !q.EffectiveEndDate);
    }

    get dashForNoPreferredRegionTags() {
        return '—';
    }

    get preferredRegionTags() {
        // Apex can return toLabel labels or raw multipicklist API values.
        const values = (this.recordData?.HOT_PreferredRegions__c || '')
            .split(';')
            .map((value) => value.trim())
            .filter(Boolean);
        const tags = values.map(
            (value) =>
                TAG_DEFINITIONS.find(({ id, label }) => id === value || label === value) || { id: value, label: value }
        );
        return [...new Map(tags.map((tag) => [tag.id, tag])).values()];
    }

    get hasPreferredRegionTags() {
        return this.preferredRegionTags.length > 0;
    }

    formatFields(definitions) {
        return definitions.map(({ field, label, boolean, lookup }) => {
            const rawValue = this.recordData?.[field];
            let value = lookup ? rawValue?.Name : rawValue;
            if (boolean && typeof rawValue === 'boolean') {
                value = rawValue ? 'Ja' : 'Nei';
            }
            return { label, value: value === undefined || value === null || value === '' ? '—' : value };
        });
    }

    get backButtonLabel() {
        return this.serviceAppointmentId ? 'Tilbake til oppdragsdetaljer' : 'Tilbake til tjenesteressurser';
    }

    handleBack() {
        if (window.history && window.history.length > 1) {
            window.history.back();
            return;
        }

        if (this.serviceAppointmentId) {
            this[NavigationMixin.Navigate]({
                type: 'comm__namedPage',
                attributes: { name: 'Oppdragsdetaljer__c' },
                state: { c__recordId: this.serviceAppointmentId }
            });
            return;
        }

        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: {
                name: 'Tjenesteressurser__c'
            }
        });
    }
}
