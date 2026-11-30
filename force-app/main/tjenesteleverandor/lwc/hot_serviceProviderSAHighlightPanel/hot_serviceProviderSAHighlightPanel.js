import { LightningElement, api } from 'lwc';

export default class HotServiceProviderSAHighlightPanel extends LightningElement {
    @api appointmentNumber;
    @api accountName;
    @api subject;
    @api providerStatus;
    @api workTypeName;
    @api assignmentType;
    @api serviceTerritory;
}
