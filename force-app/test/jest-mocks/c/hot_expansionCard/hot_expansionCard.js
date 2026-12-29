import { LightningElement, api } from 'lwc';

export default class HotExpansionCard extends LightningElement {
    @api open;
    @api color;
}
