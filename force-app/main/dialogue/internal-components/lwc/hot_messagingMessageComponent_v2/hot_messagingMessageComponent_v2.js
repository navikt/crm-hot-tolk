import { LightningElement, api, wire, track } from 'lwc';
import createThread from '@salesforce/apex/HOT_MessageHelper.createThreadDispatcher';
import getUserContactId from '@salesforce/apex/HOT_MessageHelper.getUserContactId';
import getThreadsAndParticipants from '@salesforce/apex/HOT_ThreadParticipants.getParticipantsByRelatedObjectAndThreadTypes';
import getAccountOnRequest from '@salesforce/apex/HOT_MessageHelper.getAccountOnRequest';
import getRequestInformation from '@salesforce/apex/HOT_MessageHelper.getRequestInformationAndAccessCheck';
import getWorkOrderInformation from '@salesforce/apex/HOT_MessageHelper.getWorkOrderInformationAndAccessCheck';
import getWageClaimInformation from '@salesforce/apex/HOT_MessageHelper.getWageClaimInformationAndAccessCheck';
import getServiceAppointmentInformation from '@salesforce/apex/HOT_MessageHelper.getServiceAppointmentInformationAndAccessCheck';
import getThreadTypesOfInterest from '@salesforce/apex/HOT_MessageHelper.getThreadTypesOfInterest';
import getInterestedResourceInformation from '@salesforce/apex/HOT_MessageHelper.getInterestedResourceInformationAndAccessCheck';
import getAccountOnWorkOrder from '@salesforce/apex/HOT_MessageHelper.getAccountOnWorkOrder';
import getThreadInformation from '@salesforce/apex/HOT_ThreadDetailController.getThreadDetails';
import checkIsOnlyEmployedInterpreter from '@salesforce/apex/HOT_ThreadDetailController.isOnlyEmployedInterpreter';
import setLastMessageFrom from '@salesforce/apex/HOT_MessageHelper.setLastMessageFrom';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { createRecord } from 'lightning/uiRecordApi';
import FORM_FACTOR from '@salesforce/client/formFactor';

export default class hot_messagingMessageComponent extends LightningElement {
    relatedObjectId;
    isThreadSummaryLoaded = false;
    defaultActiveTab = 'tab1';
    selectedTab;
    loadedTabIds = ['tab1'];
    pendingFocusThreadType;
    visibleTabIds = [];
    overflowTabIds = [];
    showMessageInput = true;
    serviceAppointmentNewThreadType;
    //show flows
    userSetToRedactionFlow = false;
    ordererSetToRedactionFlow = false;
    userInterpreterSetToRedactionFlow = false;
    interpreterInterpreterSetToRedactionFlow = false;
    interpreterSetToRedactionFlow = false;
    officeSetToRedactionFlow = false;
    tjenesteleverandorFormidlerSetToRedactionFlow = false;
    tjenesteleverandorTolkSetToRedactionFlow = false;
    runningThreadCreate = false;
    //flow variables
    userRedactionFlowVariables = [];
    ordererRedactionFlowVariables = [];
    userInterpreterRedactionFlowVariables = [];
    interpreterInterpreterRedactionFlowVariables = [];
    interpreterRedactionFlowVariables = [];
    officeRedactionFlowVariables = [];
    tjenesteleverandorFormidlerRedactionFlowVariables = [];
    tjenesteleverandorTolkRedactionFlowVariables = [];
    noAccess = false;
    noAccessMessage = 'Du har ikke tilgang til samtaler';

    messageTemplates = {
        'HOT_TOLK-TOLK': '',
        'HOT_BRUKER-TOLK': '',
        'HOT_BESTILLER-FORMIDLER': '',
        'HOT_BRUKER-FORMIDLER': '',
        'HOT_TOLK-RESSURSKONTOR': '',
        'HOT_TOLK-FORMIDLER': '',
        'HOT_TJENESTELEVERANDOR-FORMIDLER': '',
        'HOT_TJENESTELEVERANDOR-TOLK': ''
    };

    openThreads = {
        'HOT_TOLK-TOLK': null,
        'HOT_BRUKER-TOLK': null,
        'HOT_BESTILLER-FORMIDLER': null,
        'HOT_BRUKER-FORMIDLER': null,
        'HOT_TOLK-RESSURSKONTOR': null,
        'HOT_TOLK-FORMIDLER': null,
        'HOT_TJENESTELEVERANDOR-FORMIDLER': null,
        'HOT_TJENESTELEVERANDOR-TOLK': null
    };
    threadLabels = {
        'HOT_TOLK-TOLK': 'Samtale med medtolker',
        'HOT_BRUKER-TOLK': 'Samtale med bruker og tolk',
        'HOT_BESTILLER-FORMIDLER': 'Samtale med bestiller',
        'HOT_BRUKER-FORMIDLER': 'Samtale med bruker',
        'HOT_TOLK-RESSURSKONTOR': 'Samtale med tolk',
        'HOT_TOLK-FORMIDLER': 'Samtale med tolk',
        'HOT_TJENESTELEVERANDOR-FORMIDLER': 'Samtale med tjenesteleverandør',
        'HOT_TJENESTELEVERANDOR-TOLK': 'Samtale mellom tjenesteleverandør og tolk'
    };
    threadCmpMap = {
        'HOT_TOLK-TOLK': '[data-int-int-thread]',
        'HOT_BRUKER-TOLK': '[data-user-int-thread]',
        'HOT_BESTILLER-FORMIDLER': '[data-orderer-thread]',
        'HOT_BRUKER-FORMIDLER': '[data-user-thread]',
        'HOT_TOLK-RESSURSKONTOR': '[data-office-thread]',
        'HOT_TOLK-FORMIDLER': '[data-int-thread]',
        'HOT_TJENESTELEVERANDOR-FORMIDLER': '[data-tjenesteleverandor-formidler-thread]',
        'HOT_TJENESTELEVERANDOR-TOLK': '[data-tjenesteleverandor-tolk-thread]'
    };
    threadMockCmpMap = {
        'HOT_TOLK-TOLK': '[data-int-int-thread-mock]',
        'HOT_BRUKER-TOLK': '[data-user-int-thread-mock]',
        'HOT_BESTILLER-FORMIDLER': '[data-orderer-thread-mock]',
        'HOT_BRUKER-FORMIDLER': '[data-user-thread-mock]',
        'HOT_TOLK-RESSURSKONTOR': '[data-office-thread-mock]',
        'HOT_TOLK-FORMIDLER': '[data-int-thread-mock]',
        'HOT_TJENESTELEVERANDOR-FORMIDLER': '[data-tjenesteleverandor-formidler-thread-mock]',
        'HOT_TJENESTELEVERANDOR-TOLK': '[data-tjenesteleverandor-tolk-thread-mock]'
    };
    tabLabels = {
        'HOT_TOLK-TOLK': {
            open: 'Medtolker',
            new: 'Ny samtale med medtolker'
        },
        'HOT_BRUKER-TOLK': {
            open: 'Bruker og tolk',
            new: 'Ny samtale med bruker og tolk'
        },
        'HOT_BESTILLER-FORMIDLER': {
            open: 'Bestiller',
            new: 'Ny samtale med bestiller'
        },
        'HOT_BRUKER-FORMIDLER': {
            open: 'Bruker',
            new: 'Ny samtale med bruker'
        },
        'HOT_TOLK-RESSURSKONTOR': {
            open: 'Tolk',
            new: 'Ny samtale med tolk'
        },
        'HOT_TOLK-FORMIDLER': {
            open: 'Tolk',
            new: 'Ny samtale med tolk'
        },
        'HOT_TJENESTELEVERANDOR-FORMIDLER': {
            open: 'Tjenesteleverandør',
            new: 'Ny samtale med tjenesteleverandør'
        },
        'HOT_TJENESTELEVERANDOR-TOLK': {
            open: 'Tjenesteleverandør og tolk',
            new: 'Ny samtale med tjenesteleverandør og tolk'
        }
    };
    tabByThreadTypesMap = {
        'HOT_TOLK-TOLK': 'tab5',
        'HOT_BRUKER-TOLK': 'tab4',
        'HOT_BESTILLER-FORMIDLER': 'tab3',
        'HOT_BRUKER-FORMIDLER': 'tab2',
        'HOT_TOLK-RESSURSKONTOR': 'tab7',
        'HOT_TOLK-FORMIDLER': 'tab6',
        'HOT_TJENESTELEVERANDOR-FORMIDLER': 'tab8',
        'HOT_TJENESTELEVERANDOR-TOLK': 'tab9'
    };
    @track
    threadTypesOfInterest = [];
    @track threadsAndParticipants;

    @track errorMessage;
    @track noAssignedResource = false;
    @track interestedResourceIsAssigned = false;
    threadParticipants;

    userContactId;

    @api recordId;
    @api objectApiName;

    @wire(getUserContactId)
    wiredUserContactId({ data }) {
        if (data) this.userContactId = data;
    }

    accountId;
    accountResult;
    @wire(getAccountOnRequest, { recordId: '$recordId' })
    wiredAccount(result) {
        this.accountResult = result;
        if (result.data) {
            this.accountId = result.data;
        }
    }

    renderedCallback() {
        this.ensureResizeObserver();
        this.recalculateTabOverflow();

        if (this.pendingFocusThreadType) {
            this.focusTabInputByType(this.pendingFocusThreadType);
            this.pendingFocusThreadType = null;
        }
    }

    disconnectedCallback() {
        if (this.resizeObserver) {
            this.resizeObserver.disconnect();
            this.resizeObserver = null;
        }
    }

    ensureResizeObserver() {
        if (this.resizeObserver || typeof ResizeObserver === 'undefined') {
            return;
        }

        const tabHeader = this.template.querySelector('.customTabHeader');
        if (!tabHeader) {
            return;
        }

        this.resizeObserver = new ResizeObserver(() => {
            this.recalculateTabOverflow();
        });
        this.resizeObserver.observe(tabHeader);
    }

    recalculateTabOverflow() {
        const tabHeader = this.template.querySelector('.customTabHeader');
        const measureContainer = this.template.querySelector('.tabMeasureContainer');
        const tabs = this.allTabs;

        if (!tabHeader || !measureContainer || tabs.length === 0) {
            return;
        }

        const availableWidth = tabHeader.clientWidth;
        if (!availableWidth) {
            return;
        }

        const headerStyles = window.getComputedStyle(tabHeader);
        const gapSize = parseFloat(headerStyles.columnGap || headerStyles.gap || '0') || 0;

        const tabWidths = new Map();
        measureContainer.querySelectorAll('[data-measure-tab]').forEach((button) => {
            const tabId = button.dataset.measureTab;
            tabWidths.set(tabId, button.offsetWidth);
        });

        const moreButtonWidth = measureContainer.querySelector('.tabMeasureMore')?.offsetWidth || 88;

        const visible = [];
        const overflow = [];
        let usedWidth = 0;

        tabs.forEach((tab) => {
            const nextWidth = tabWidths.get(tab.id) || 120;
            const nextUsedWidth = usedWidth + (visible.length > 0 ? gapSize : 0) + nextWidth;

            if (nextUsedWidth <= availableWidth) {
                visible.push(tab.id);
                usedWidth = nextUsedWidth;
            } else {
                overflow.push(tab.id);
            }
        });

        if (overflow.length > 0) {
            while (
                visible.length > 1 &&
                usedWidth + (visible.length > 0 ? gapSize : 0) + moreButtonWidth > availableWidth
            ) {
                const movedTabId = visible.pop();
                overflow.unshift(movedTabId);

                usedWidth = visible.reduce((sum, tabId, index) => {
                    const width = tabWidths.get(tabId) || 120;
                    return sum + (index > 0 ? gapSize : 0) + width;
                }, 0);
            }
        }

        const activeTabId = this.activeTab;
        const activeInOverflow = overflow.includes(activeTabId);
        if (activeInOverflow && visible.length > 0) {
            const displaced = visible[visible.length - 1];
            visible[visible.length - 1] = activeTabId;

            const activeIndex = overflow.indexOf(activeTabId);
            overflow.splice(activeIndex, 1);

            if (displaced !== activeTabId) {
                overflow.unshift(displaced);
            }
        }

        if (!this.arraysEqual(this.visibleTabIds, visible)) {
            this.visibleTabIds = visible;
        }
        if (!this.arraysEqual(this.overflowTabIds, overflow)) {
            this.overflowTabIds = overflow;
        }
    }

    arraysEqual(left, right) {
        if (left.length !== right.length) {
            return false;
        }
        return left.every((value, index) => value === right[index]);
    }
    connectedCallback() {
        this.relatedObjectId = this.recordId;
        if (this.objectApiName === 'HOT_Request__c') {
            getRequestInformation({ recordId: this.recordId })
                .then((result) => {
                    if (result.IsAccountEqualOrderer__c == true) {
                        this.threadTypesOfInterest = ['HOT_BRUKER-FORMIDLER'];
                    } else if (result.Account__c == null && result.Orderer__c != null) {
                        this.threadTypesOfInterest = ['HOT_BESTILLER-FORMIDLER'];
                    } else if (result.Account__c != null && result.Orderer__c == null) {
                        this.threadTypesOfInterest = ['HOT_BRUKER-FORMIDLER'];
                    } else {
                        this.threadTypesOfInterest = ['HOT_BRUKER-FORMIDLER', 'HOT_BESTILLER-FORMIDLER'];
                    }
                })
                .catch((error) => {
                    if (error?.body?.message == 'No access') {
                        this.noAccess = true;
                        this.noAccessMessage = 'Du har ikke tilgang til samtaler på denne forespørselen';
                    }
                    console.log(error);
                })
                .finally(() => {
                    this.getThreadAndParticipants();
                });
        } else if (this.objectApiName === 'WorkOrder') {
            getWorkOrderInformation({ recordId: this.recordId })
                .then((result) => {
                    if (result.HOT_TotalNumberOfInterpreters__c > 1) {
                        this.threadTypesOfInterest = ['HOT_TOLK-TOLK', 'HOT_BRUKER-TOLK'];
                    } else {
                        this.threadTypesOfInterest = ['HOT_BRUKER-TOLK'];
                    }

                    // work orders with status canceled should not show message input
                    if (
                        (this.threadTypesOfInterest.includes('HOT_BRUKER-TOLK') ||
                            this.threadTypesOfInterest.includes('HOT_TOLK-TOLK')) &&
                        result.Status === 'Canceled'
                    ) {
                        return checkIsOnlyEmployedInterpreter().then((hasPermission) => {
                            if (hasPermission) {
                                this.showMessageInput = false;
                            }
                        });
                    }
                })
                .catch((error) => {
                    if (error?.body?.message == 'No access') {
                        this.noAccess = true;
                        this.noAccessMessage = 'Du har ikke tilgang til samtaler på denne arbeidsordren';
                    }
                    console.log(error);
                })
                .finally(() => {
                    this.getThreadAndParticipants();
                });
        } else if (this.objectApiName === 'HOT_WageClaim__c') {
            getWageClaimInformation({ recordId: this.recordId })
                .then(() => {
                    this.threadTypesOfInterest = ['HOT_TOLK-RESSURSKONTOR'];
                })
                .catch((error) => {
                    if (error?.body?.message == 'No access') {
                        this.noAccess = true;
                        this.noAccessMessage = 'Du har ikke tilgang til samtaler på dette lønnskravet';
                    }
                    console.log(error);
                })
                .finally(() => {
                    this.getThreadAndParticipants();
                });
        } else if (this.objectApiName === 'ServiceAppointment') {
            getServiceAppointmentInformation({ recordId: this.recordId })
                .then((appointment) => {
                    this.serviceAppointmentNewThreadType = appointment.HOT_IsReleasedToTjenesteleverandor__c
                        ? 'HOT_TJENESTELEVERANDOR-FORMIDLER'
                        : 'HOT_TOLK-FORMIDLER';
                    return getThreadTypesOfInterest({ recordId: this.recordId });
                })
                .then((threadTypes) => {
                    this.threadTypesOfInterest = threadTypes;
                })
                .catch((error) => {
                    if (error?.body?.message == 'No access') {
                        this.noAccess = true;
                        this.noAccessMessage = 'Du har ikke tilgang til samtaler på dette oppdraget';
                    }
                    console.log(error);
                })
                .finally(() => {
                    this.getThreadAndParticipants();
                });
        } else if (this.objectApiName === 'HOT_InterestedResource__c') {
            getInterestedResourceInformation({ recordId: this.recordId })
                .then(() => {
                    this.threadTypesOfInterest = ['HOT_TOLK-FORMIDLER'];
                })
                .catch((error) => {
                    if (error?.body?.message == 'No access') {
                        this.noAccess = true;
                        this.noAccessMessage = 'Du har ikke tilgang til samtaler på denne interesserte ressursen';
                    }
                    console.log(error);
                })
                .finally(() => {
                    this.getThreadAndParticipants();
                });
        } else if (this.objectApiName === 'Thread__c') {
            getThreadInformation({ recordId: this.recordId })
                .then((result) => {
                    this.relatedObjectId = result.CRM_Related_Object__c ?? result.Id;
                    this.threadTypesOfInterest = [result.CRM_Thread_Type__c];

                    if (
                        result.HOT_WorkOrder__r?.Status === 'Canceled' &&
                        result.CRM_Related_Object_Type__c === 'WorkOrder'
                    ) {
                        return checkIsOnlyEmployedInterpreter().then((hasPermission) => {
                            if (hasPermission) {
                                this.showMessageInput = false;
                            }
                        });
                    }

                    return null;
                })
                .catch((error) => {
                    if (error?.body?.message == 'No access') {
                        this.noAccess = true;
                        this.noAccessMessage = 'Du har ikke tilgang til samtaler på denne samtalen';
                    }
                    console.log(error);
                })
                .finally(() => {
                    this.getThreadAndParticipants();
                });
        } else {
            console.log('Not supportet object for messaging component');
        }
    }

    async getThreadAndParticipants() {
        if (this.threadTypesOfInterest == null || this.threadTypesOfInterest.length === 0) {
            this.isThreadSummaryLoaded = true;
            console.log('No thread types of interest defined, skipping getThreadsAndParticipants');
            return;
        }
        try {
            const result = await getThreadsAndParticipants({
                relatedObjectId: this.relatedObjectId,
                threadTypesOfInterest: this.threadTypesOfInterest
            });
            this.threadsAndParticipants = result;
        } catch (error) {
            console.log('Error getting threads and participants: ');
            console.log(error);
        }
        this.isThreadSummaryLoaded = true;
    }
    setToRedaction(event, name) {
        event.stopPropagation();
        const toolbaractionEvent = new CustomEvent('toolbaraction', {
            bubbles: true,
            composed: true,
            detail: {
                name: name
            }
        });
        event.target.dispatchEvent(toolbaractionEvent);
    }
    userRedaction(event) {
        this.setToRedaction(event, 'userredactionclicked');
    }
    ordererRedaction(event) {
        this.setToRedaction(event, 'ordererredactionclicked');
    }
    userInterpreterRedaction(event) {
        this.setToRedaction(event, 'userinterpreterredactionclicked');
    }
    interpreterInterpreterRedaction(event) {
        this.setToRedaction(event, 'interpreterinterpreterredactionclicked');
    }
    interpreterRedaction(event) {
        this.setToRedaction(event, 'interpreterredactionclicked');
    }
    officeRedaction(event) {
        this.setToRedaction(event, 'officeredactionclicked');
    }
    tjenesteleverandorFormidlerRedaction(event) {
        this.setToRedaction(event, 'tjenesteleverandorformidlerredactionclicked');
    }
    userToolbarAction(event) {
        if (event.detail.name === 'userredactionclicked' && event.detail.threadId) {
            this.userRedactionFlowVariables = [
                {
                    name: 'recordId',
                    type: 'String',
                    value: event.detail.threadId
                }
            ];
            this.userSetToRedactionFlow = true;
        }
    }
    ordererToolbarAction(event) {
        if (event.detail.name === 'ordererredactionclicked' && event.detail.threadId) {
            this.ordererRedactionFlowVariables = [
                {
                    name: 'recordId',
                    type: 'String',
                    value: event.detail.threadId
                }
            ];
            this.ordererSetToRedactionFlow = true;
        }
    }
    userInterpreterToolbarAction(event) {
        if (event.detail.name === 'userinterpreterredactionclicked' && event.detail.threadId) {
            this.userInterpreterRedactionFlowVariables = [
                {
                    name: 'recordId',
                    type: 'String',
                    value: event.detail.threadId
                }
            ];
            this.userInterpreterSetToRedactionFlow = true;
        }
    }
    interpreterInterpreterToolbarAction(event) {
        if (event.detail.name === 'interpreterinterpreterredactionclicked' && event.detail.threadId) {
            this.interpreterInterpreterRedactionFlowVariables = [
                {
                    name: 'recordId',
                    type: 'String',
                    value: event.detail.threadId
                }
            ];
            this.interpreterInterpreterSetToRedactionFlow = true;
        }
    }
    interpreterToolbarAction(event) {
        if (event.detail.name === 'interpreterredactionclicked' && event.detail.threadId) {
            this.interpreterRedactionFlowVariables = [
                {
                    name: 'recordId',
                    type: 'String',
                    value: event.detail.threadId
                }
            ];
            this.interpreterSetToRedactionFlow = true;
        }
    }
    officeToolbarAction(event) {
        if (event.detail.name === 'officeredactionclicked' && event.detail.threadId) {
            this.officeRedactionFlowVariables = [
                {
                    name: 'recordId',
                    type: 'String',
                    value: event.detail.threadId
                }
            ];
            this.officeSetToRedactionFlow = true;
        }
    }
    tjenesteleverandorFormidlerToolbarAction(event) {
        if (event.detail.name === 'tjenesteleverandorformidlerredactionclicked' && event.detail.threadId) {
            this.tjenesteleverandorFormidlerRedactionFlowVariables = [
                {
                    name: 'recordId',
                    type: 'String',
                    value: event.detail.threadId
                }
            ];
            this.tjenesteleverandorFormidlerSetToRedactionFlow = true;
        }
    }
    tjenesteleverandorTolkToolbarAction(event) {
        if (event.detail.name === 'tjenesteleverandortolkredactionclicked' && event.detail.threadId) {
            this.tjenesteleverandorTolkRedactionFlowVariables = [
                {
                    name: 'recordId',
                    type: 'String',
                    value: event.detail.threadId
                }
            ];
            this.tjenesteleverandorTolkSetToRedactionFlow = true;
        }
    }
    handleUserRedactionFlowStatusChange(event) {
        if (event.detail.status === 'FINISHED') {
            this.userRedactionFlowVariables = [];
            this.userSetToRedactionFlow = false;
        }
    }
    handleOrdererRedactionFlowStatusChange(event) {
        if (event.detail.status === 'FINISHED') {
            this.ordererRedactionFlowVariables = [];
            this.ordererSetToRedactionFlow = false;
        }
    }
    handleUserInterpreterRedactionFlowStatusChange(event) {
        if (event.detail.status === 'FINISHED') {
            this.userInterpreterRedactionFlowVariables = [];
            this.userInterpreterSetToRedactionFlow = false;
        }
    }
    handleInterpreterInterpreterRedactionFlowStatusChange(event) {
        if (event.detail.status === 'FINISHED') {
            this.interpreterInterpreterRedactionFlowVariables = [];
            this.interpreterInterpreterSetToRedactionFlow = false;
        }
    }
    handleInterpreterRedactionFlowStatusChange(event) {
        if (event.detail.status === 'FINISHED') {
            this.interpreterRedactionFlowVariables = [];
            this.interpreterSetToRedactionFlow = false;
        }
    }
    handleOfficeRedactionFlowStatusChange(event) {
        if (event.detail.status === 'FINISHED') {
            this.officeRedactionFlowVariables = [];
            this.officeSetToRedactionFlow = false;
        }
    }
    handleTjenesteleverandorFormidlerRedactionFlowStatusChange(event) {
        if (event.detail.status === 'FINISHED') {
            this.tjenesteleverandorFormidlerRedactionFlowVariables = [];
            this.tjenesteleverandorFormidlerSetToRedactionFlow = false;
        }
    }
    handleTjenesteleverandorTolkRedactionFlowStatusChange(event) {
        if (event.detail.status === 'FINISHED') {
            this.tjenesteleverandorTolkRedactionFlowVariables = [];
            this.tjenesteleverandorTolkSetToRedactionFlow = false;
        }
    }
    get userMessageTemplate() {
        return this.messageTemplates['HOT_BRUKER-FORMIDLER'];
    }
    get ordererMessageTemplate() {
        return this.messageTemplates['HOT_BESTILLER-FORMIDLER'];
    }
    get interpreterMessageTemplate() {
        return this.messageTemplates['HOT_TOLK-FORMIDLER'];
    }
    get userInterpreterMessageTemplate() {
        return this.messageTemplates['HOT_BRUKER-TOLK'];
    }
    get interpreterInterpreterMessageTemplate() {
        return this.messageTemplates['HOT_TOLK-TOLK'];
    }
    get officeMessageTemplate() {
        return this.messageTemplates['HOT_TOLK-RESSURSKONTOR'];
    }
    get tjenesteleverandorFormidlerMessageTemplate() {
        return this.messageTemplates['HOT_TJENESTELEVERANDOR-FORMIDLER'];
    }
    get tjenesteleverandorTolkMessageTemplate() {
        return this.messageTemplates['HOT_TJENESTELEVERANDOR-TOLK'];
    }
    get participants() {
        if (this.threadParticipants) {
            return this.threadParticipants.map((participant) => {
                return {
                    label: participant.name + (participant.role ? ' (' + participant.role + ')' : ''),
                    iconName: 'standard:account',
                    key: Math.floor(Math.random() * 1000000),
                    theme: 'slds-theme_info'
                };
            });
        }
        return null;
    }
    get participantsReadBy() {
        if (this.threadParticipants) {
            return this.threadParticipants
                .filter((participant) => {
                    return participant.hasRead;
                })
                .map((participant) => {
                    return {
                        label: participant.name + (participant.role ? ' (' + participant.role + ')' : ''),
                        iconName: 'standard:account',
                        key: Math.floor(Math.random() * 1000000),
                        theme: 'slds-theme_success'
                    };
                });
        }
        return null;
    }
    get visibleThreadTypes() {
        if (this.objectApiName !== 'ServiceAppointment') {
            return this.threadTypesOfInterest;
        }
        if (!this.threadsAndParticipants) {
            return [];
        }
        return this.threadTypesOfInterest.filter(
            (type) => type === this.serviceAppointmentNewThreadType || this.hasThreadsOfType(type)
        );
    }

    hasThreadsOfType(type) {
        return Object.keys(this.threadsAndParticipants?.[type] ?? {}).length > 0;
    }

    get threadsAndParticipantsByType() {
        if (!this.threadsAndParticipants) {
            return [];
        }
        return this.visibleThreadTypes.map((type) => {
            const hasThreads = this.hasThreadsOfType(type);
            let result = {
                label: this.threadLabels[type],
                key: type,
                hasThreads: hasThreads,
                threads: !hasThreads
                    ? null
                    : Object.keys(this.threadsAndParticipants[type]).map((threadId) => {
                          return {
                              threadId: threadId,
                              participants: this.threadsAndParticipants[type][threadId].map((participant) => {
                                  return {
                                      label: participant.name + (participant.role ? ' (' + participant.role + ')' : ''),
                                      iconName: 'standard:account',
                                      key: Math.floor(Math.random() * 1000000),
                                      theme: 'slds-theme_info'
                                  };
                              }),
                              participantsReadBy: this.threadsAndParticipants[type][threadId]
                                  .filter((participant) => participant.hasRead)
                                  .map((participant) => {
                                      return {
                                          label:
                                              participant.name +
                                              (participant.role ? ' (' + participant.role + ')' : ''),
                                          iconName: 'standard:account',
                                          key: Math.floor(Math.random() * 1000000),
                                          theme: 'slds-theme_success'
                                      };
                                  })
                          };
                      })
            };
            return result;
        });
    }

    get showUserThreadTab() {
        return this.threadTypesOfInterest.includes('HOT_BRUKER-FORMIDLER') && this.isThreadSummaryLoaded;
    }
    get showOrderThreadTab() {
        return this.threadTypesOfInterest.includes('HOT_BESTILLER-FORMIDLER') && this.isThreadSummaryLoaded;
    }
    get showUserInterpreterThreadTab() {
        return this.threadTypesOfInterest.includes('HOT_BRUKER-TOLK') && this.isThreadSummaryLoaded;
    }
    get showInterpreterInterpreterThreadTab() {
        return this.threadTypesOfInterest.includes('HOT_TOLK-TOLK') && this.isThreadSummaryLoaded;
    }
    get showInterpreterThreadTab() {
        return this.visibleThreadTypes.includes('HOT_TOLK-FORMIDLER') && this.isThreadSummaryLoaded;
    }
    get showOfficeThreadTab() {
        return this.threadTypesOfInterest.includes('HOT_TOLK-RESSURSKONTOR') && this.isThreadSummaryLoaded;
    }

    get showTjenesteleverandorFormidlerThreadTab() {
        return this.visibleThreadTypes.includes('HOT_TJENESTELEVERANDOR-FORMIDLER') && this.isThreadSummaryLoaded;
    }

    get showTjenesteleverandorTolkThreadTab() {
        return this.visibleThreadTypes.includes('HOT_TJENESTELEVERANDOR-TOLK') && this.isThreadSummaryLoaded;
    }

    get openUserThreads() {
        return this.openThreadsByType('HOT_BRUKER-FORMIDLER');
    }
    get userThreadTabLabel() {
        return this.tabLabelByType('HOT_BRUKER-FORMIDLER');
    }
    get openOrdererThreads() {
        return this.openThreadsByType('HOT_BESTILLER-FORMIDLER');
    }
    get ordererThreadTabLabel() {
        return this.tabLabelByType('HOT_BESTILLER-FORMIDLER');
    }
    get openUserInterpreterThreads() {
        return this.openThreadsByType('HOT_BRUKER-TOLK');
    }
    get userInterpreterThreadTabLabel() {
        return this.tabLabelByType('HOT_BRUKER-TOLK');
    }
    get openInterpreterInterpreterThreads() {
        return this.openThreadsByType('HOT_TOLK-TOLK');
    }
    get interpreterInterpreterThreadTabLabel() {
        return this.tabLabelByType('HOT_TOLK-TOLK');
    }
    get openInterpreterThreads() {
        return this.openThreadsByType('HOT_TOLK-FORMIDLER');
    }
    get interpreterThreadTabLabel() {
        return this.tabLabelByType('HOT_TOLK-FORMIDLER');
    }
    get openOfficeThreads() {
        return this.openThreadsByType('HOT_TOLK-RESSURSKONTOR');
    }
    get officeThreadTabLabel() {
        return this.tabLabelByType('HOT_TOLK-RESSURSKONTOR');
    }
    get openTjenesteleverandorFormidlerThreads() {
        return this.openThreadsByType('HOT_TJENESTELEVERANDOR-FORMIDLER');
    }
    get tjenesteleverandorFormidlerThreadTabLabel() {
        if (this.objectApiName === 'ServiceAppointment' && this.hasThreadsOfType('HOT_TJENESTELEVERANDOR-FORMIDLER')) {
            return this.threadLabels['HOT_TJENESTELEVERANDOR-FORMIDLER'];
        }
        return this.tabLabelByType('HOT_TJENESTELEVERANDOR-FORMIDLER');
    }
    get openTjenesteleverandorTolkThreads() {
        return this.openThreadsByType('HOT_TJENESTELEVERANDOR-TOLK');
    }
    get tjenesteleverandorTolkThreadTabLabel() {
        return this.tabLabelByType('HOT_TJENESTELEVERANDOR-TOLK');
    }
    getThreadInitialMessage(target) {
        return `Samtale med ${target} er ikke påbegynt enda. Skriv en melding for å starte samtalen.`;
    }

    get userThreadInitialMessage() {
        return this.getThreadInitialMessage('bruker');
    }
    get ordererThreadInitialMessage() {
        return this.getThreadInitialMessage('bestiller');
    }
    get userInterpreterThreadInitialMessage() {
        return this.getThreadInitialMessage('bruker og tolk');
    }
    get interpreterInterpreterThreadInitialMessage() {
        return this.getThreadInitialMessage('medtolker');
    }
    get interpreterThreadInitialMessage() {
        return this.getThreadInitialMessage('tolk');
    }
    get officeThreadInitialMessage() {
        return this.getThreadInitialMessage('ressurskontor');
    }
    get tjenesteleverandorFormidlerThreadInitialMessage() {
        return this.getThreadInitialMessage('tjenesteleverandør');
    }
    get tjenesteleverandorTolkThreadInitialMessage() {
        return this.getThreadInitialMessage('tjenesteleverandør og tolk');
    }

    get summaryLoading() {
        return !this.isThreadSummaryLoaded;
    }

    get allTabs() {
        const tabs = [{ id: 'tab1', label: 'Oppsummering' }];

        if (this.showUserThreadTab) {
            tabs.push({ id: 'tab2', label: this.userThreadTabLabel });
        }
        if (this.showOrderThreadTab) {
            tabs.push({ id: 'tab3', label: this.ordererThreadTabLabel });
        }
        if (this.showUserInterpreterThreadTab) {
            tabs.push({ id: 'tab4', label: this.userInterpreterThreadTabLabel });
        }
        if (this.showInterpreterInterpreterThreadTab) {
            tabs.push({ id: 'tab5', label: this.interpreterInterpreterThreadTabLabel });
        }
        if (this.showInterpreterThreadTab) {
            tabs.push({ id: 'tab6', label: this.interpreterThreadTabLabel });
        }
        if (this.showOfficeThreadTab) {
            tabs.push({ id: 'tab7', label: this.officeThreadTabLabel });
        }
        if (this.showTjenesteleverandorFormidlerThreadTab) {
            tabs.push({ id: 'tab8', label: this.tjenesteleverandorFormidlerThreadTabLabel });
        }
        if (this.showTjenesteleverandorTolkThreadTab) {
            tabs.push({ id: 'tab9', label: this.tjenesteleverandorTolkThreadTabLabel });
        }

        return tabs;
    }

    getTabColorClass(tabId) {
        const tabColorMap = {
            tab1: 'tabColor--summary',
            tab2: 'tabColor--user',
            tab3: 'tabColor--orderer',
            tab4: 'tabColor--userInterpreter',
            tab5: 'tabColor--interpreterInterpreter',
            tab6: 'tabColor--interpreter',
            tab7: 'tabColor--office',
            tab8: 'tabColor--tjenesteleverandorFormidler',
            tab9: 'tabColor--tjenesteleverandorInterpreter'
        };
        return tabColorMap[tabId] || '';
    }

    get visibleTabs() {
        const fallbackTabs = this.allTabs;

        if (this.isMobileFormFactor) {
            return fallbackTabs.map((tab) => {
                const baseClass =
                    this.activeTab === tab.id ? 'customTabButton customTabButtonActive' : 'customTabButton';
                const colorClass = this.getTabColorClass(tab.id);
                return {
                    ...tab,
                    className: colorClass ? `${baseClass} ${colorClass}` : baseClass
                };
            });
        }

        const visibleTabSet = new Set(this.visibleTabIds);
        const tabs = fallbackTabs.filter((tab) => visibleTabSet.has(tab.id));
        const resolvedTabs = tabs.length > 0 ? tabs : fallbackTabs;

        return resolvedTabs.map((tab) => {
            const baseClass = this.activeTab === tab.id ? 'customTabButton customTabButtonActive' : 'customTabButton';
            const colorClass = this.getTabColorClass(tab.id);
            return {
                ...tab,
                className: colorClass ? `${baseClass} ${colorClass}` : baseClass
            };
        });
    }

    get overflowTabs() {
        const overflowTabSet = new Set(this.overflowTabIds);
        return this.allTabs
            .filter((tab) => overflowTabSet.has(tab.id))
            .map((tab) => ({
                ...tab,
                className: this.getTabColorClass(tab.id)
            }));
    }

    get hasOverflowTabs() {
        return !this.isMobileFormFactor && this.overflowTabIds.length > 0;
    }

    get isMobileFormFactor() {
        return FORM_FACTOR === 'Small';
    }

    get tabHeaderClass() {
        return this.isMobileFormFactor ? 'customTabHeader customTabHeader--mobileScrollable' : 'customTabHeader';
    }

    get tabPanelClass() {
        const colorClass = this.getTabColorClass(this.activeTab);
        return colorClass ? `customTabPanel ${colorClass}` : 'customTabPanel';
    }

    isTabLoaded(tabId) {
        return this.activeTab === tabId || this.loadedTabIds.includes(tabId);
    }

    loadTab(tabId) {
        if (!tabId || this.loadedTabIds.includes(tabId)) {
            return;
        }
        this.loadedTabIds = [...this.loadedTabIds, tabId];
    }

    getTabContentClass(tabId) {
        return this.activeTab === tabId ? 'tabContent tabContent--active' : 'tabContent tabContent--hidden';
    }

    get isTab1Loaded() {
        return this.isTabLoaded('tab1');
    }

    get isTab2Loaded() {
        return this.isTabLoaded('tab2');
    }

    get isTab3Loaded() {
        return this.isTabLoaded('tab3');
    }

    get isTab4Loaded() {
        return this.isTabLoaded('tab4');
    }

    get isTab5Loaded() {
        return this.isTabLoaded('tab5');
    }

    get isTab6Loaded() {
        return this.isTabLoaded('tab6');
    }

    get isTab7Loaded() {
        return this.isTabLoaded('tab7');
    }

    get isTab8Loaded() {
        return this.isTabLoaded('tab8');
    }
    get isTab9Loaded() {
        return this.isTabLoaded('tab9');
    }

    get tab1ContentClass() {
        return this.getTabContentClass('tab1');
    }

    get tab2ContentClass() {
        return `messageComponentTabContainer ${this.getTabContentClass('tab2')}`;
    }

    get tab3ContentClass() {
        return `messageComponentTabContainer ${this.getTabContentClass('tab3')}`;
    }

    get tab4ContentClass() {
        return `messageComponentTabContainer ${this.getTabContentClass('tab4')}`;
    }

    get tab5ContentClass() {
        return `messageComponentTabContainer ${this.getTabContentClass('tab5')}`;
    }

    get tab6ContentClass() {
        return `messageComponentTabContainer ${this.getTabContentClass('tab6')}`;
    }

    get tab7ContentClass() {
        return `messageComponentTabContainer ${this.getTabContentClass('tab7')}`;
    }
    get tab8ContentClass() {
        return `messageComponentTabContainer ${this.getTabContentClass('tab8')}`;
    }
    get tab9ContentClass() {
        return `messageComponentTabContainer ${this.getTabContentClass('tab9')}`;
    }

    get isTab1Active() {
        return this.activeTab === 'tab1';
    }

    get isTab2Active() {
        return this.showUserThreadTab && this.activeTab === 'tab2';
    }

    get isTab3Active() {
        return this.showOrderThreadTab && this.activeTab === 'tab3';
    }

    get isTab4Active() {
        return this.showUserInterpreterThreadTab && this.activeTab === 'tab4';
    }

    get isTab5Active() {
        return this.showInterpreterInterpreterThreadTab && this.activeTab === 'tab5';
    }

    get isTab6Active() {
        return this.showInterpreterThreadTab && this.activeTab === 'tab6';
    }

    get isTab7Active() {
        return this.showOfficeThreadTab && this.activeTab === 'tab7';
    }

    get isTab8Active() {
        return this.showTjenesteleverandorFormidlerThreadTab && this.activeTab === 'tab8';
    }

    get isTab9Active() {
        return this.showTjenesteleverandorTolkThreadTab && this.activeTab === 'tab9';
    }

    get isTab10Active() {
        return this.showNewThreadTab && this.activeTab === 'tab10';
    }

    get tab1Class() {
        return this.isTab1Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab2Class() {
        return this.isTab2Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab3Class() {
        return this.isTab3Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab4Class() {
        return this.isTab4Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab5Class() {
        return this.isTab5Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab6Class() {
        return this.isTab6Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab7Class() {
        return this.isTab7Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab8Class() {
        return this.isTab8Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab9Class() {
        return this.isTab9Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    get tab10Class() {
        return this.isTab10Active ? 'customTabButton customTabButtonActive' : 'customTabButton';
    }

    isTabVisible(tabName) {
        return this.allTabs.some((tab) => tab.id === tabName);
    }

    get activeTab() {
        if (this.selectedTab && this.isTabVisible(this.selectedTab)) {
            return this.selectedTab;
        }

        const openThreadType = this.findOpenThread();
        if (openThreadType) {
            return this.tabByThreadTypesMap[openThreadType];
        }
        const [firstVisibleThreadType] = this.visibleThreadTypes;
        if (firstVisibleThreadType) {
            return this.tabByThreadTypesMap[firstVisibleThreadType];
        }
        return this.defaultActiveTab;
    }
    handleTabClick(event) {
        const nextTab = event.currentTarget?.dataset?.tab;
        this.selectTab(nextTab);
    }

    handleMoreTabSelect(event) {
        const nextTab = event.detail?.value;
        this.selectTab(nextTab);
    }

    selectTab(nextTab) {
        if (!nextTab || nextTab === this.activeTab || !this.isTabVisible(nextTab)) {
            return;
        }

        const currentTab = this.activeTab;
        this.loadTab(currentTab);
        this.loadTab(nextTab);
        this.selectedTab = nextTab;
        this.pendingFocusThreadType = null;

        const tabHandlerMap = {
            tab1: this.summaryTabHandler,
            tab2: this.userThreadTabHandler,
            tab3: this.ordererThreadTabHandler,
            tab4: this.userInterpreterThreadTabHandler,
            tab5: this.interpreterInterpreterThreadTabHandler,
            tab6: this.interpreterThreadTabHandler,
            tab7: this.officeThreadTabHandler,
            tab8: this.tjenesteleverandorFormidlerThreadTabHandler,
            tab9: this.tjenesteleverandorTolkThreadTabHandler
        };
        const tabHandler = tabHandlerMap[nextTab];
        if (tabHandler) {
            tabHandler.call(this);
        }

        this.recalculateTabOverflow();
    }

    findOpenThread() {
        if (!this.threadsAndParticipants || !this.threadTypesOfInterest) {
            console.log('threadsAndParticipants or threadTypesOfInterest is null');
            return null;
        }
        return this.threadTypesOfInterest.find((type) => {
            return this.openThreadsByType(type) != null;
        });
    }
    openThreadsByType(type) {
        if (!this.threadsAndParticipants) {
            console.log('threadsAndParticipants is null');
            return null;
        }
        if (!Object.keys(this.threadsAndParticipants).includes(type)) {
            console.log(`Cannot find ${type} in threadsAndParticipants`);
            return null;
        }
        if (!this.threadsAndParticipants[type] || !(Object.keys(this.threadsAndParticipants[type]).length > 0)) {
            console.log(`No threads found for ${type}`);
            return null;
        }
        return Object.keys(this.threadsAndParticipants[type]).map((threadId) => {
            return {
                Id: threadId //this.threadsAndParticipants[type][threadId]
            };
        });
    }
    tabLabelByType(threadType) {
        return this.openThreadsByType(threadType) ? this.tabLabels[threadType].open : this.tabLabels[threadType].new;
    }
    summaryTabHandler() {
        this.getThreadAndParticipants();
    }
    userThreadTabHandler() {
        this.tabHandlerByType('HOT_BRUKER-FORMIDLER');
    }
    ordererThreadTabHandler() {
        this.tabHandlerByType('HOT_BESTILLER-FORMIDLER');
    }
    userInterpreterThreadTabHandler() {
        this.tabHandlerByType('HOT_BRUKER-TOLK');
    }
    interpreterInterpreterThreadTabHandler() {
        this.tabHandlerByType('HOT_TOLK-TOLK');
    }
    interpreterThreadTabHandler() {
        this.tabHandlerByType('HOT_TOLK-FORMIDLER');
    }
    officeThreadTabHandler() {
        this.tabHandlerByType('HOT_TOLK-RESSURSKONTOR');
    }
    tjenesteleverandorFormidlerThreadTabHandler() {
        this.tabHandlerByType('HOT_TJENESTELEVERANDOR-FORMIDLER');
    }
    tjenesteleverandorTolkThreadTabHandler() {
        this.tabHandlerByType('HOT_TJENESTELEVERANDOR-TOLK');
    }

    focusTabInputByType(threadType) {
        if (this.openThreadsByType(threadType)) {
            let threadCmp = this.template.querySelector(this.threadCmpMap[threadType]);
            if (threadCmp) {
                threadCmp.focusOnInput();
            }
        } else {
            let threadMockCmp = this.template.querySelector(this.threadMockCmpMap[threadType]);
            if (threadMockCmp) {
                threadMockCmp.focusOnInput();
            }
        }
    }

    tabHandlerByType(threadType) {
        this.pendingFocusThreadType = threadType;
        /*
        this.newThreadWithType(threadType);
        */
    }
    handleCreateUserThreadWithMessage(event) {
        this.newThreadWithTypeAndMessage('HOT_BRUKER-FORMIDLER', event.detail);
    }
    handleCreateOrdererThreadWithMessage(event) {
        this.newThreadWithTypeAndMessage('HOT_BESTILLER-FORMIDLER', event.detail);
    }
    handleCreateUserInterpreterThreadWithMessage(event) {
        this.newThreadWithTypeAndMessage('HOT_BRUKER-TOLK', event.detail);
    }
    handleCreateInterpreterInterpreterThreadWithMessage(event) {
        this.newThreadWithTypeAndMessage('HOT_TOLK-TOLK', event.detail);
    }
    handleCreateInterpreterThreadWithMessage(event) {
        this.newThreadWithTypeAndMessage('HOT_TOLK-FORMIDLER', event.detail);
    }
    handleCreateOfficeThreadWithMessage(event) {
        this.newThreadWithTypeAndMessage('HOT_TOLK-RESSURSKONTOR', event.detail);
    }
    handleCreateTjenesteleverandorFormidlerThreadWithMessage(event) {
        console.log('går inn her');
        this.newThreadWithTypeAndMessage('HOT_TJENESTELEVERANDOR-FORMIDLER', event.detail);
    }
    handleCreateTjenesteleverandorTolkThreadWithMessage(event) {
        this.newThreadWithTypeAndMessage('HOT_TJENESTELEVERANDOR-TOLK', event.detail);
    }
    async newThreadWithTypeAndMessage(threadType, message) {
        this.runningThreadCreate = true;
        let thread;
        if (this.accountId == undefined) {
            try {
                this.accountId = await getAccountOnWorkOrder({ recordId: this.recordId });
            } catch (error) {
                console.error(JSON.stringify(error), error);

                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Feil ved opprettelse av samtale',
                        message: 'Samtalen kunne ikke bli opprettet',
                        variant: 'error'
                    })
                );
                this.runningThreadCreate = false;
                return;
            }
        }
        try {
            thread = await createThread({
                recordId: this.recordId,
                accountId: this.accountId,
                type: threadType
            });
        } catch (error) {
            if (this.objectApiName === 'HOT_InterestedResource__c' && error.body.message === 'thread exist') {
                this.interestedResourceIsAssigned = true;
            } else if (this.objectApiName === 'ServiceAppointment' && error.body.message === 'no employee') {
                this.noAssignedResource = true;
            } else {
                console.error(JSON.stringify(error), error);
            }
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Feil ved opprettelse av samtale',
                    message: 'Samtalen kunne ikke bli opprettet',
                    variant: 'error'
                })
            );
            this.runningThreadCreate = false;
            return;
        }
        try {
            const fields = message;
            fields.CRM_Thread__c = thread.Id;
            await createRecord({
                apiName: 'Message__c',
                fields: fields
            });
        } catch (error) {
            this.messageTemplates[threadType] = message.CRM_Message_Text__c;
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Feil ved sending av melding',
                    message: 'Meldingen kunne ikke bli sendt',
                    variant: 'error'
                })
            );
            console.error(JSON.stringify(error), error);
        }
        setLastMessageFrom({ threadId: thread.Id, fromContactId: 'ansatt/formidler' })
            .then(() => {
                console.log('Last message from set to contact');
            })
            .catch((error) => {
                console.error('Error setting last message from: ', JSON.stringify(error), error);
            });
        try {
            await this.getThreadAndParticipants();
        } catch (error) {
            console.error(JSON.stringify(error), error);
        }
        this.runningThreadCreate = false;
    }
}
