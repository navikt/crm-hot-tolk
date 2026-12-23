import { LightningElement, api } from 'lwc';
import { FlowAttributeChangeEvent } from 'lightning/flowSupport';
import timeZone from '@salesforce/i18n/timeZone';

export default class HotMassTransferServiceProviderPreview extends LightningElement {
    rows = [];
    timeZone = timeZone;
    notesById = {};

    @api
    get reviewRows() {
        return this._reviewRows;
    }

    set reviewRows(value) {
        this._reviewRows = value;
        this.rows = (value ? JSON.parse(value) : [])
            .map(({ appointment, reason }) => ({
                ...appointment,
                reason,
                screenInterpreter: appointment.HOT_IsScreenInterpreterNew__c ? 'Ja' : 'Nei',
                noteLabel: `Beskjed til tjenesteleverandør for ${appointment.AppointmentNumber}`
            }))
            .sort((left, right) =>
                left.AppointmentNumber.localeCompare(right.AppointmentNumber, 'nb', { numeric: true })
            );
    }

    @api
    get editedNotes() {
        return JSON.stringify(this.notesById);
    }

    get hasEligibleAppointments() {
        return this.rows.some((row) => !row.reason);
    }

    get sections() {
        const eligible = this.rows.filter((row) => !row.reason);
        const ineligible = this.rows.filter((row) => row.reason);
        const sections = [
            {
                key: 'eligible',
                className: 'review-section review-section_eligible',
                title: 'Oppdrag som kan overføres',
                lastColumnLabel: 'Beskjed til leverandør',
                emptyMessage: 'Ingen av de valgte oppdragene kan overføres.',
                isEmpty: eligible.length === 0,
                rows: eligible
            }
        ];
        if (ineligible.length > 0) {
            sections.push({
                key: 'ineligible',
                className: 'review-section review-section_ineligible',
                title: 'Oppdrag som ikke kan overføres',
                lastColumnLabel: 'Årsak',
                rows: ineligible
            });
        }
        return sections;
    }

    @api validate() {
        return this.hasEligibleAppointments
            ? { isValid: true }
            : { isValid: false, errorMessage: 'Ingen av de valgte oppdragene kan overføres.' };
    }

    handleNoteChange(event) {
        const { recordId } = event.currentTarget.dataset;
        this.notesById = { ...this.notesById, [recordId]: event.detail.value || null };
        this.dispatchEvent(new FlowAttributeChangeEvent('editedNotes', this.editedNotes));
    }
}
