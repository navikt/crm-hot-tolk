import { LightningElement, wire } from 'lwc';
import getSRDetails from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceDetails';
import getServiceResourceSkills from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceSkills';
import getServiceResourceAppointments from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceAppointments';
import getServiceResourceWageClaims from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceWageClaims';
import getServiceResourceInterests from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceInterests';
import getServiceResourceHistoricalAssignments from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceHistoricalAssignments';
import getServiceResourceAbsences from '@salesforce/apex/HOT_SPServiceResourceController.getServiceResourceAbsences';
import { formatDate, formatDatetime } from 'c/datetimeFormatterNorwegianTime';
import { NavigationMixin, CurrentPageReference } from 'lightning/navigation';
import {
    serviceAppointmentColumns,
    wageClaimColumns,
    interestedResourceColumns,
    historicalAssignmentColumns,
    absenceColumns
} from './columns';

const APPOINTMENT_STATUS_LABELS = {
    Scheduled: 'Reservert',
    Dispatched: 'Tildelt',
    Completed: 'Dekket'
};

const HISTORICAL_ASSIGNMENT_STATUS_LABELS = {
    Completed: 'Dekket',
    'Cannot Complete': 'Udekket'
};

const ABSENCE_TYPE_LABELS = {
    Vacation: 'Ferie',
    Medical: 'Sykdom',
    Medisinsk: 'Sykdom',
    Other: 'Annet',
    'Outlook Absence': 'Outlook-fravær'
};

const TAB_LIST = [
    {
        id: 'appointments',
        label: 'Oppdrag',
        columns: serviceAppointmentColumns,
        appointmentIdField: 'Id',
        errorBannerTitle: 'Kunne ikke laste oppdrag.',
        emptyBannerTitle: 'Ingen oppdrag å vise.'
    },
    {
        id: 'wageClaims',
        label: 'Rett på honorar',
        columns: wageClaimColumns,
        appointmentIdField: 'ServiceAppointment__c',
        errorBannerTitle: 'Kunne ikke laste rett på honorar.',
        emptyBannerTitle: 'Finner ikke rett på honorar'
    },
    {
        id: 'interestedAppointments',
        label: 'Interesserte ressurser',
        columns: interestedResourceColumns,
        appointmentIdField: 'ServiceAppointment__c',
        errorBannerTitle: 'Kunne ikke laste interesserte ressurser.',
        emptyBannerTitle: 'Ingen interesserte ressurser å vise.'
    },
    {
        id: 'historicalAssignments',
        label: 'Historisk tildelte ressurser',
        columns: historicalAssignmentColumns,
        appointmentIdField: 'ServiceAppointment__c',
        errorBannerTitle: 'Kunne ikke laste historiske tildelinger.',
        emptyBannerTitle: 'Ingen historiske tildelinger å vise.'
    },
    {
        id: 'absences',
        label: 'Fravær',
        columns: absenceColumns,
        infoBannerTitle: 'Fraværslisten er kun til informasjon. Radene kan ikke åpnes.',
        errorBannerTitle: 'Kunne ikke laste fravær.',
        emptyBannerTitle: 'Ingen fravær å vise.'
    }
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
    backTo;
    recordData;
    qualifications;
    appointments;
    hasAppointmentsError = false;
    wageClaims;
    hasWageClaimsError = false;
    interestedResources;
    hasInterestedResourcesError = false;
    historicalAssignments;
    hasHistoricalAssignmentsError = false;
    absences;
    hasAbsencesError = false;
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
        this.backTo = pageReference.state?.c__backTo;
        const recordId = pageReference.state?.c__recordId;
        if (recordId !== this.routeRecordId || !recordId) {
            this.recordData = undefined;
            this.appointments = undefined;
            this.hasAppointmentsError = false;
            this.wageClaims = undefined;
            this.hasWageClaimsError = false;
            this.interestedResources = undefined;
            this.hasInterestedResourcesError = false;
            this.historicalAssignments = undefined;
            this.hasHistoricalAssignmentsError = false;
            this.absences = undefined;
            this.hasAbsencesError = false;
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

    @wire(getServiceResourceAppointments, { resourceId: '$loadedResourceId' })
    wiredAppointments({ data, error }) {
        if (data) {
            this.appointments = data.map((appointment) => ({
                ...appointment,
                Status: APPOINTMENT_STATUS_LABELS[appointment.Status] ?? appointment.Status,
                earliestStartPermitted: appointment.EarliestStartTime
                    ? formatDatetime(appointment.EarliestStartTime)
                    : '',
                dueDate: appointment.DueDate ? formatDatetime(appointment.DueDate) : ''
            }));
            this.hasAppointmentsError = false;
        } else if (error) {
            this.appointments = undefined;
            this.hasAppointmentsError = true;
        }
    }

    @wire(getServiceResourceWageClaims, { resourceId: '$loadedResourceId' })
    wiredWageClaims({ data, error }) {
        if (data) {
            this.wageClaims = data.map((claim) => ({
                ...claim,
                startTime: claim.StartTime__c ? formatDatetime(claim.StartTime__c) : '',
                endTime: claim.EndTime__c ? formatDatetime(claim.EndTime__c) : ''
            }));
            this.hasWageClaimsError = false;
        } else if (error) {
            this.wageClaims = undefined;
            this.hasWageClaimsError = true;
        }
    }

    @wire(getServiceResourceInterests, { resourceId: '$loadedResourceId' })
    wiredInterestedResources({ data, error }) {
        if (data) {
            this.interestedResources = data;
            this.hasInterestedResourcesError = false;
        } else if (error) {
            this.interestedResources = undefined;
            this.hasInterestedResourcesError = true;
        }
    }

    @wire(getServiceResourceHistoricalAssignments, { resourceId: '$loadedResourceId' })
    wiredHistoricalAssignments({ data, error }) {
        if (data) {
            this.historicalAssignments = data.map((assignment) => ({
                ...assignment,
                Status__c: HISTORICAL_ASSIGNMENT_STATUS_LABELS[assignment.Status__c] ?? assignment.Status__c,
                appointmentNumber: assignment.ServiceAppointment__r?.AppointmentNumber,
                scheduledStart: assignment.SchedStartTime__c ? formatDatetime(assignment.SchedStartTime__c) : '',
                scheduledEnd: assignment.SchedEndTime__c ? formatDatetime(assignment.SchedEndTime__c) : '',
                canceledDate: assignment.CanceledDate__c ? formatDate(assignment.CanceledDate__c) : ''
            }));
            this.hasHistoricalAssignmentsError = false;
        } else if (error) {
            this.historicalAssignments = undefined;
            this.hasHistoricalAssignmentsError = true;
        }
    }

    @wire(getServiceResourceAbsences, { resourceId: '$loadedResourceId' })
    wiredAbsences({ data, error }) {
        if (data) {
            this.absences = data.map((absence) => ({
                ...absence,
                Type: ABSENCE_TYPE_LABELS[absence.Type] ?? absence.Type,
                startTime: absence.Start ? formatDatetime(absence.Start) : '',
                endTime: absence.End ? formatDatetime(absence.End) : ''
            }));
            this.hasAbsencesError = false;
        } else if (error) {
            this.absences = undefined;
            this.hasAbsencesError = true;
        }
    }

    get loadedResourceId() {
        return this.recordData?.Id;
    }

    get tabList() {
        const wiredTabs = {
            appointments: { records: this.appointments, hasError: this.hasAppointmentsError },
            wageClaims: { records: this.wageClaims, hasError: this.hasWageClaimsError },
            interestedAppointments: { records: this.interestedResources, hasError: this.hasInterestedResourcesError },
            historicalAssignments: {
                records: this.historicalAssignments,
                hasError: this.hasHistoricalAssignmentsError
            },
            absences: { records: this.absences, hasError: this.hasAbsencesError }
        };

        return TAB_LIST.map((tab) => {
            const selected = tab.id === this.activeTabId;
            const { records, hasError } = wiredTabs[tab.id];

            return {
                ...tab,
                records,
                loading: records === undefined && !hasError,
                loadingTitle: `Laster ${tab.label.toLowerCase()}`,
                errorMessage: hasError ? tab.errorBannerTitle : undefined,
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
        const { appointmentIdField } = currentTarget.dataset;
        if (!appointmentIdField) {
            return;
        }

        const appointmentId = detail?.[appointmentIdField];
        if (!appointmentId) {
            console.warn('Kan ikke åpne oppdragsdetaljer: Raden har ikke et tilknyttet oppdrag.');
            return;
        }

        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: { name: 'Oppdragsdetaljer__c' },
            state: { c__recordId: appointmentId, c__returnServiceResourceId: this.recordId }
        });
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
        if (this.serviceAppointmentId) {
            return 'Tilbake til oppdragsdetaljer';
        }
        return this.backTo === 'resourceList' ? 'Tilbake til tjenesteressurser' : 'Tilbake';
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
