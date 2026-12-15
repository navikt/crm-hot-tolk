import { LightningElement, api } from 'lwc';

export default class HotResourceTestStub extends LightningElement {
    @api title;
    @api size;
    @api type;
    @api contentView;
    @api appointmentNumber;
    @api subject;
    @api details;
    @api serviceAppointmentId;
    @api serviceAppointmentStatus;
}
