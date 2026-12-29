import { LightningElement, api } from 'lwc';

export default class HotTag extends LightningElement {
    @api label;
    @api color;
    @api size;
    @api variant;
}
