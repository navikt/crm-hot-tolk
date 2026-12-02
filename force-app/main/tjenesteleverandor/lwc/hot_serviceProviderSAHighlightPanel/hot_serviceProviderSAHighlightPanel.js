import { LightningElement, api } from 'lwc';

export default class HotServiceProviderSAHighlightPanel extends LightningElement {
    @api appointmentNumber;
    @api accountName;
    @api subject;
    @api details = [];
    @api buttons = [];

    get hasActions() {
        return this.buttons.length > 0;
    }

    handleAction(event) {
        this.dispatchEvent(new CustomEvent('action', { detail: { value: event.currentTarget.value } }));
    }

    get showTitleSeparator() {
        return Boolean(this.accountName && this.subject);
    }

    get inlineDetails() {
        return this.details.map((detail, index) => ({
            ...detail,
            showSeparator: index > 0
        }));
    }
}
