import { LightningElement } from 'lwc';

export default class HotTindSnowfall extends LightningElement {
    get isSnowSeason() {
        const today = new Date();
        const month = today.getMonth();
        return month === 11 || (month === 10 && today.getDate() === 30);
    }
}
