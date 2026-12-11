import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';

const FLOW_API_NAME = 'HOT_SPRegisterWantedServiceResource';

export default class Hot_wantedServiceResource extends LightningElement {
    @api recordId;
    @api startImmediately = false;
    routeRecordId;
    showFlow = false;
    flowStarted = false;
    showRegistrationSuccess = false;

    connectedCallback() {
        this.showFlow = this.startImmediately;
    }

    get effectiveRecordId() {
        return this.recordId || this.routeRecordId;
    }

    @wire(CurrentPageReference)
    handlePageReference(pageReference) {
        this.routeRecordId = pageReference?.state?.c__recordId;
    }

    handleWantedInterpreter() {
        if (this.showFlow) {
            this.showFlow = false;
            this.flowStarted = false;
            return;
        }

        if (!this.effectiveRecordId) {
            return;
        }

        this.showFlow = true;
        this.showRegistrationSuccess = false;
    }

    handleFlowStatusChange(event) {
        const { status, outputVariables } = event.detail;
        if (status !== 'FINISHED' && status !== 'FINISHED_SCREEN') {
            return;
        }

        this.showFlow = false;
        this.flowStarted = false;
        this.showRegistrationSuccess = (outputVariables || []).some(
            ({ name, value }) => name === 'registrationSucceeded' && value === true
        );
        if (this.showRegistrationSuccess) {
            this.dispatchEvent(new CustomEvent('resourceregistered'));
        }
    }

    handleDone() {
        this.dispatchEvent(new CustomEvent('done'));
    }

    get wantedInterpreterButtonLabel() {
        return this.showFlow ? 'Avbryt' : 'Ønsk en tolk';
    }

    renderedCallback() {
        if (!this.showFlow || this.flowStarted || !this.effectiveRecordId) {
            return;
        }

        const flow = this.template.querySelector('lightning-flow');
        if (flow) {
            this.flowStarted = true;
            flow.startFlow(FLOW_API_NAME, [
                {
                    name: 'recordId',
                    type: 'String',
                    value: this.effectiveRecordId
                }
            ]);
        }
    }
}
