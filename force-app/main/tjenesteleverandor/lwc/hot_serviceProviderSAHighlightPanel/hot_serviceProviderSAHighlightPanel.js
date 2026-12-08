import { LightningElement, api } from 'lwc';

export default class HotServiceProviderSAHighlightPanel extends LightningElement {
    @api appointmentNumber;
    @api subject;
    @api details = [];
    get inlineDetails() {
        return this.details.map((detail, index) => ({
            ...detail,
            showSeparator: index > 0
        }));
    }
}
