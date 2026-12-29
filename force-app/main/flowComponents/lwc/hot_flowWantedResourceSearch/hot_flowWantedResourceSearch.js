import { LightningElement, api, wire } from 'lwc';
import { FlowAttributeChangeEvent } from 'lightning/flowSupport';
import getAllServiceResources from '@salesforce/apex/HOT_ServiceResourceController.getAllServiceResources';
import getResourceDetails from '@salesforce/apex/HOT_ServiceResourceController.getResourceDetails';

export default class Hot_flowWantedResourceSearch extends LightningElement {
    @api label;
    @api placeholder = 'Søk';
    @api clearButton = false;
    @api searchFreelances = false;
    @api searchEmployees = false;
    @api searchServiceProviderDispatcher = false;
    @api value = '';
    @api excludedServiceResourceId;

    _recordId;
    _initialServiceResourceId;
    resourcesLoaded = false;
    preselectionHandled = false;
    userInteracted = false;
    selectionVersion = 0;
    preselectionError;

    @api
    get recordId() {
        return this._recordId;
    }

    set recordId(value) {
        this._recordId = value;
        this.initializePreselection();
    }

    @api
    get initialServiceResourceId() {
        return this._initialServiceResourceId;
    }

    set initialServiceResourceId(value) {
        if (this._initialServiceResourceId !== value) {
            this._initialServiceResourceId = value;
            this.preselectionHandled = false;
            if (!this.userInteracted) {
                this.selectionVersion += 1;
                this.isLoadingDetails = false;
                this.preselectionError = undefined;
                this.detailsError = undefined;
                this.selectedResource = undefined;
                this.searchText = '';
                if (this.value) {
                    this.value = '';
                    if (this.isConnected) {
                        this.dispatchEvent(new FlowAttributeChangeEvent('value', this.value));
                    }
                }
            }
            this.initializePreselection();
        }
    }

    searchText = '';
    serviceResources = [];
    resourcesError;
    selectedResource;
    isLoadingDetails = false;
    detailsError;

    connectedCallback() {
        this.initializePreselection();
    }

    @wire(getAllServiceResources, {
        searchFreelances: '$searchFreelances',
        searchEmployees: '$searchEmployees',
        searchServiceProviderDispatcher: '$searchServiceProviderDispatcher'
    })
    wiredServiceResources({ data, error }) {
        if (data) {
            this.serviceResources = data;
            this.resourcesLoaded = true;
            this.resourcesError = undefined;
            this.initializePreselection();
        } else if (error) {
            this.serviceResources = [];
            this.resourcesLoaded = false;
            this.resourcesError = error;
        }
    }

    initializePreselection() {
        if (
            !this.isConnected ||
            !this.recordId ||
            !this.initialServiceResourceId ||
            !this.resourcesLoaded ||
            this.preselectionHandled ||
            this.userInteracted
        ) {
            return;
        }
        this.preselectionHandled = true;
        const resource = this.serviceResources.find(
            (item) => item.Id === this.initialServiceResourceId && item.Id !== this.excludedServiceResourceId
        );
        if (!resource) {
            this.preselectionError = true;
            return;
        }
        this.selectResource(resource, true);
    }

    handleChange(event) {
        this.userInteracted = true;
        this.selectionVersion += 1;
        this.isLoadingDetails = false;
        this.preselectionError = undefined;
        this.searchText = event.target.value;
        this.value = '';
        this.selectedResource = undefined;
        this.detailsError = undefined;
        this.dispatchEvent(new FlowAttributeChangeEvent('value', this.value));
    }

    handleClear() {
        this.userInteracted = true;
        this.selectionVersion += 1;
        this.isLoadingDetails = false;
        this.preselectionError = undefined;
        this.searchText = '';
        this.value = '';
        this.selectedResource = undefined;
        this.detailsError = undefined;
        this.dispatchEvent(new FlowAttributeChangeEvent('value', this.value));
        this.template.querySelector('input')?.focus();
    }

    handleKeyDown(event) {
        if (event.key === 'Escape' && this.searchText) {
            event.preventDefault();
            this.handleClear();
        }
    }

    handleResourceSelect(event) {
        const resourceId = event.currentTarget.dataset.resourceId;
        const resource = this.serviceResources.find(
            (item) => item.Id === resourceId && item.Id !== this.excludedServiceResourceId
        );
        if (!resource) {
            return;
        }

        this.userInteracted = true;
        this.preselectionError = undefined;
        this.selectResource(resource, false);
    }

    async selectResource(resource, preselected) {
        const version = ++this.selectionVersion;
        this.searchText = resource.Name;
        this.selectedResource = undefined;
        this.detailsError = undefined;
        if (!preselected) {
            this.value = resource.Id;
            this.dispatchEvent(new FlowAttributeChangeEvent('value', this.value));
        }

        if (!this.recordId) {
            return;
        }

        this.isLoadingDetails = true;
        try {
            const details = await getResourceDetails({
                resourceId: resource.Id,
                serviceAppointmentId: this.recordId
            });
            if (version !== this.selectionVersion) {
                return;
            }
            if (preselected && resource.Id === this.excludedServiceResourceId) {
                this.preselectionError = true;
                return;
            }
            if (!details || details.id !== resource.Id) {
                throw new Error('Invalid service resource details');
            }
            this.selectedResource = details;
            if (preselected) {
                this.value = resource.Id;
                this.dispatchEvent(new FlowAttributeChangeEvent('value', this.value));
            }
        } catch (error) {
            if (version === this.selectionVersion) {
                this.detailsError = error;
            }
        } finally {
            if (version === this.selectionVersion) {
                this.isLoadingDetails = false;
            }
        }
    }

    get matchingResources() {
        const query = this.searchText.trim();
        if (query.length < 2 || this.value) {
            return [];
        }

        const normalizedQuery = query.toLocaleLowerCase('nb-NO').replace(/\s+/g, ' ');
        return this.serviceResources
            .filter((resource) => resource.Name && resource.Id !== this.excludedServiceResourceId)
            .map((resource) => {
                const words = resource.Name.trim().toLocaleLowerCase('nb-NO').split(/\s+/);
                const wordIndex = words.findIndex((word, index) =>
                    words.slice(index).join(' ').startsWith(normalizedQuery)
                );
                return { resource, wordIndex };
            })
            .filter((match) => match.wordIndex !== -1)
            .sort(
                (left, right) =>
                    left.wordIndex - right.wordIndex ||
                    left.resource.Name.localeCompare(right.resource.Name, 'nb-NO', { sensitivity: 'base' })
            )
            .slice(0, 5)
            .map((match) => match.resource);
    }

    get showResults() {
        return this.searchText.trim().length >= 2 && !this.value && this.matchingResources.length > 0;
    }

    get hasRegionMismatch() {
        return Boolean(this.selectedResource?.serviceTerritoryName && !this.selectedResource.regionMatches);
    }

    get overlapLabel() {
        return this.selectedResource?.hasOverlap ? 'Overlappende oppdrag' : 'Tilgjengelig';
    }

    get overlapColor() {
        return this.selectedResource?.hasOverlap ? 'danger' : 'success';
    }

    get showClearButton() {
        return this.clearButton !== false && Boolean(this.searchText);
    }
}
