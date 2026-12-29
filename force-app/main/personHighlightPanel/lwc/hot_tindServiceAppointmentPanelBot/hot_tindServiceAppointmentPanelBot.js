import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { getFieldValue, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import hasFormidlerAccess from '@salesforce/customPermission/HOT_AccessToFormidlerActions';
import hasDeleteFilesAccess from '@salesforce/customPermission/HOT_DeleteFiles';
import HotFlowModal from 'c/hot_flowModal';

const OBJECT = 'ServiceAppointment';
const STATUS = `${OBJECT}.Status`;
const RELEASED_TO_PROVIDER = `${OBJECT}.HOT_IsReleasedToTjenesteleverandor__c`;
const UNASSIGNABLE_STATUSES = new Set(['Completed', 'Canceled', 'Annul', 'In Progress', 'Cannot Complete']);

const ACTIONS = [
    { name: 'edit', label: 'Rediger' },
    { name: 'clone', label: 'Klone' },
    { name: 'deleteFiles', label: 'Slett filer', flowApiName: 'Delete_Content_Document_Link' },
    { name: 'changeStatus', label: 'Endre status', flowApiName: 'HOT_ChangeServiceAppointmentStatus_V1' },
    {
        name: 'assignOrReserve',
        label: 'Reserver eller tildel tolk',
        flowApiName: 'HOT_AssignOrReserveServiceAppointment'
    },
    { name: 'requestInterpreter', label: 'Ønsk en tolk', flowApiName: 'HOT_RegisterWantedServiceResourceInternal' },
    { name: 'transferToProvider', label: 'Overfør til leverandør', flowApiName: 'HOT_ReleaseToTjenesteleverandor' }
];

export default class HotTindServiceAppointmentPanelBot extends NavigationMixin(LightningElement) {
    @api recordId;
    @api appointment;
    @api objectInfo;

    get actions() {
        if (!hasFormidlerAccess) {
            return [];
        }

        const status = getFieldValue(this.appointment, STATUS);
        const isNotReleasedToProvider = getFieldValue(this.appointment, RELEASED_TO_PROVIDER) === false;
        const visibility = {
            edit: this.objectInfo?.updateable === true,
            clone: this.objectInfo?.createable === true,
            deleteFiles: hasDeleteFilesAccess === true,
            changeStatus: isNotReleasedToProvider,
            assignOrReserve: isNotReleasedToProvider && Boolean(status) && !UNASSIGNABLE_STATUSES.has(status),
            requestInterpreter: isNotReleasedToProvider,
            transferToProvider: isNotReleasedToProvider
        };

        return ACTIONS.filter(({ name }) => visibility[name]);
    }

    get hasActions() {
        return this.actions.length > 0;
    }

    async handleAction(event) {
        const action = this.actions.find(({ name }) => name === event.currentTarget.dataset.action);
        if (!action) {
            console.error('Service Appointment action is not available.');
            return;
        }

        if (!action.flowApiName) {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId: this.recordId, objectApiName: OBJECT, actionName: action.name }
            });
            return;
        }

        const recordId = this.recordId;
        try {
            const result = await HotFlowModal.open({
                size: 'small',
                flowApiName: action.flowApiName,
                flowLabel: action.label,
                recordId
            });
            if (result === 'FINISHED' || result === 'FINISHED_SCREEN') {
                await notifyRecordUpdateAvailable([{ recordId }]);
            }
        } catch (error) {
            console.error('Error running Service Appointment action:', error);
            this.dispatchEvent(
                new ShowToastEvent({
                    title: action.label,
                    message: 'Handlingen kunne ikke fullføres.',
                    variant: 'error'
                })
            );
        }
    }
}
