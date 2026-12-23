import { LightningElement, api } from 'lwc';

export default class Hot_serviceProviderCommonTable extends LightningElement {
    @api columns;
    @api records;
    @api ariaLabel;
    @api iconByValue;

    @api checkbox = false;
    @api readOnly = false;
    @api checkedRows = [];
    selectedRowId;
    showAllRows = false;
    _rowCount;
    // Content size of the table: little, normal, big, or enourmous
    _contentSize = 'normal';

    @api
    get rowCount() {
        return this._rowCount;
    }

    set rowCount(value) {
        let count = typeof value === 'string' && value.trim() !== '' ? Number(value) : (value ?? undefined);
        if (count !== undefined && (!Number.isSafeInteger(count) || count < 0)) {
            console.warn('Unsupported table row count. Use a non-negative integer. Default is all rows.', value);
            count = undefined;
        }

        if (count !== this._rowCount) {
            this.showAllRows = false;
        }
        this._rowCount = count;
    }

    @api
    get contentSize() {
        return this._contentSize;
    }

    set contentSize(value) {
        if (value === 'little' || value === 'normal' || value === 'big' || value === 'enourmous') {
            this._contentSize = value;
        } else {
            console.warn(
                'Unsupported table content size. Use little, normal, big, or enourmous. Default is normal.',
                value
            );
            this._contentSize = 'normal';
        }
    }

    statusBadgeMap = {
        'badge-gray': ['Åpen', 'Open', 'Inaktiv'],
        'badge-blue': ['Reserved', 'Reservert', 'Scheduled', 'Assigned', 'Tildelt', 'Dispatched', 'Aktiv'],
        'badge-green': ['Dekket', 'Completed', 'Covered'],
        'badge-yellow': [
            'Interested',
            'Påmeldt',
            'Wanted',
            'Ønsket til',
            'Frigitt til frilanstolker',
            'Released to Freelance'
        ],
        'badge-red': [
            'Cannot Complete',
            'Udekket',
            'Not Assigned',
            'Ikke tildelt deg',
            'Withdrawn',
            'Tatt av oppdraget',
            'Tolk tatt av oppdraget',
            'Canceled',
            'Avlyst',
            'Canceled by Interpreter',
            'Tolk tar seg av',
            'Declined',
            'Avslått',
            'Retracted Interest',
            'Tilbaketrukket påmelding',
            'Service Appointment Retracted',
            'Oppdrag tilbaketrukket',
            'Annullert',
            'Annul',
            'Tilbaketrukket tilgjengelighet',
            'Retracted Availability'
        ]
    };

    // Maps aria-label from message icons to CSS badge classes
    statusBadgeIconByAriaLabel = {
        'Ulest melding': 'badge-yellow',
        'Ingen nye meldinger': 'badge-green'
    };

    recordMap = {};

    get hasMoreRows() {
        return this.rowCount !== undefined && this.records?.length > this.rowCount;
    }

    get cellRole() {
        return this.readOnly ? null : 'button';
    }

    get cellTabIndex() {
        return this.readOnly ? null : '0';
    }

    get showAllButton() {
        return this.hasMoreRows && !this.showAllRows;
    }

    get tableScrollClass() {
        return this.showAllRows && this.hasMoreRows ? 'table-scroll table-scroll-expanded' : 'table-scroll';
    }

    handleShowAllRows() {
        this.showAllRows = true;
        if (this.checkbox) {
            const allChecked = this.records.every((record) => this.checkedRows.includes(record.Id));
            this.template.querySelector('thead c-checkbox').setCheckboxValue(allChecked);
        }
        this.refs.tableScroll.focus();
    }

    get recordsToShow() {
        const records = [];
        this.recordMap = {};
        const subjectCount = {};

        if (!this.records || !this.columns) return records;

        const visibleRecords = this.showAllButton ? this.records.slice(0, this.rowCount) : this.records;
        for (const record of visibleRecords) {
            const fields = [];
            let subjectForAria = '';

            for (const column of this.columns) {
                const value = record?.[column.name];
                const field = {
                    name: column.name,
                    label: column.label,
                    value: value,
                    type: column.type,
                    ariaLabel: value,
                    showMobileLabel: column.showMobileLabel
                };

                if (column.svg && this.iconByValue) {
                    this.applyIconDataToField(value, field);
                }

                if (column.name === 'Status__c' || column.name === 'statusMobile' || column.name === 'Status') {
                    field.statusBadgeClass = this.getStatusBadgeClass(value);
                    field.statusBadgeLabel =
                        value === 'Frigitt til frilanstolker' || value === 'Released to Freelance'
                            ? 'Frigitt til tolk'
                            : value;
                }

                if (column.name === 'HOT_PreparationTime__c' && value) {
                    field.statusBadgeClass = 'badge-blue';
                    field.statusBadgeLabel = 'Kompensasjonssats antall';
                }

                if (column.name === 'IsActiveLabel') {
                    field.statusBadgeClass = this.getStatusBadgeClass(value);
                    field.statusBadgeLabel = field.value;
                }

                // Apply bold font weight and size to date columns
                if (column.name === 'StartAndEndDate' || column.name === 'startAndEndDateWeekday') {
                    field.cssClass = 'bold-date';
                }

                // Name of the theme aria label, this will be used for the checboxes
                if (column.name === 'HOT_FreelanceSubject__c' && value) {
                    subjectForAria = value;
                }

                fields.push(field);
            }
            const id = record.Id;

            let ariaLabelTheme = '';
            if (subjectForAria) {
                subjectCount[subjectForAria] = (subjectCount[subjectForAria] || 0) + 1;
                const partNumber = subjectCount[subjectForAria];
                ariaLabelTheme = `Velg ${subjectForAria}, del ${partNumber} av serien`;
            }

            // Store processed record and track checked state
            records.push({
                id,
                checked: this.checkedRows.includes(id),
                fields: fields,
                ariaLabelTheme: ariaLabelTheme ? `Velg ${ariaLabelTheme}` : '',
                rowClass: `row${this.readOnly ? ' read-only-row' : this.selectedRowId === id ? ' selected-row' : ''}`
            });
            this.recordMap[id] = record;
        }

        return records;
    }

    applyIconDataToField(value, field) {
        const iconData = this.iconByValue && this.iconByValue[value];
        if (!iconData) return;

        field.icon = iconData.icon;
        field.iconFill = iconData.fill;
        field.iconAriaLabel = iconData.ariaLabel;

        // Assign a CSS class based on the ariaLabel
        field.badgeClass = this.getBadgeClassByAriaLabel(iconData.ariaLabel || '');
    }

    getBadgeClassByAriaLabel(ariaLabel) {
        return this.statusBadgeIconByAriaLabel[ariaLabel] || 'badge-none';
    }

    // Returns the CSS badge class matching the given status value
    // Checks statusBadgeMap for Norwegian and English picklist values
    getStatusBadgeClass(value) {
        for (let badgeClass in this.statusBadgeMap) {
            if (this.statusBadgeMap[badgeClass].includes(value)) {
                return badgeClass;
            }
        }
        return 'badge-none';
    }

    handleOnRowClick(event) {
        if (this.readOnly) return;
        const rowId = event.currentTarget.dataset.id;
        this.selectedRowId = rowId;

        const eventToSend = new CustomEvent('rowclick', {
            detail: this.recordMap[rowId]
        });
        this.dispatchEvent(eventToSend);
    }

    handleOnRowKeyDown(event) {
        if (this.readOnly) return;
        if (event.code === 'Space') {
            const focusElement = event.target;

            // If the focused element is a checkbox, do not trigger row click
            if (focusElement.type === 'checkbox' || focusElement.closest('c-checkbox')) {
                return;
            }

            event.preventDefault();
            this.handleOnRowClick(event);
        }
    }

    sendCheckedRows() {
        const eventToSend = new CustomEvent('checkedrows', {
            detail: { checkedRows: this.checkedRows }
        });
        this.dispatchEvent(eventToSend);
    }

    @api getCheckedRows() {
        return this.checkedRows;
    }

    @api unsetCheckboxes() {
        this.template.querySelectorAll('c-checkbox').forEach((element) => {
            element.clearCheckboxValue();
        });
        this.checkedRows = [];
    }

    handleSingleCheckboxClick() {
        const rows = [...this.template.querySelectorAll('tbody tr')];
        this.checkedRows = rows
            .filter((row) => row.querySelector('c-checkbox').getValue())
            .map((row) => row.dataset.id);

        const allChecked = rows.length > 0 && this.checkedRows.length === rows.length;
        this.template.querySelector('thead c-checkbox').setCheckboxValue(allChecked);
        this.sendCheckedRows();
    }

    // Handles "select all" checkbox in table header
    handleAllCheckboxesClick(event) {
        let recordIdArray = this.resetRecordIdArray();
        this.template.querySelectorAll('c-checkbox').forEach((element) => {
            element.setCheckboxValue(event.detail);
        });
        // mark all rows as checked if header checkbox is checked
        let tempArr = recordIdArray.map((headerCheckbox) => ({ ...headerCheckbox, checked: event.detail }));
        tempArr.forEach((element) => {
            if (element.checked) {
                this.checkedRows.push(element.id);
            }
        });
        this.sendCheckedRows();
    }

    resetRecordIdArray() {
        this.checkedRows = [];
        let recordArray = Object.entries(this.recordMap);
        let recordIdArray = [];
        recordArray.forEach((element) => {
            recordIdArray.push({ id: element[0], checked: false });
        });
        return recordIdArray;
    }
}
