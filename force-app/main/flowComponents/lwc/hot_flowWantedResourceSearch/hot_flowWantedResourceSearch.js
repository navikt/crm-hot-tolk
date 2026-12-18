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
    @api recordId;
    @api excludedServiceResourceId;

    searchText = '';
    serviceResources = [];
    resourcesError;
    selectedResource;
    isLoadingDetails = false;
    detailsError;

    @wire(getAllServiceResources, {
        searchFreelances: '$searchFreelances',
        searchEmployees: '$searchEmployees',
        searchServiceProviderDispatcher: '$searchServiceProviderDispatcher'
    })
    wiredServiceResources({ data, error }) {
        if (data) {
            this.serviceResources = data;
            this.resourcesError = undefined;
        } else if (error) {
            this.serviceResources = [];
            this.resourcesError = error;
        }
    }

    handleChange(event) {
        this.searchText = event.target.value;
        this.value = '';
        this.selectedResource = undefined;
        this.detailsError = undefined;
        this.dispatchEvent(new FlowAttributeChangeEvent('value', this.value));
    }

    handleClear() {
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

    async handleResourceSelect(event) {
        const resourceId = event.currentTarget.dataset.resourceId;
        const resource = this.serviceResources.find((item) => item.Id === resourceId);
        if (!resource) {
            return;
        }

        this.searchText = resource.Name;
        this.value = resource.Id;
        this.selectedResource = undefined;
        this.detailsError = undefined;
        this.dispatchEvent(new FlowAttributeChangeEvent('value', this.value));

        if (!this.recordId) {
            return;
        }

        this.isLoadingDetails = true;
        try {
            this.selectedResource = await getResourceDetails({
                resourceId: resource.Id,
                serviceAppointmentId: this.recordId
            });
        } catch (error) {
            this.detailsError = error;
        } finally {
            this.isLoadingDetails = false;
        }
    }

    get matchingResources() {
        const query = this.searchText.trim();
        if (query.length < 2 || this.value) {
            return [];
        }

        const normalizedQuery = query.toLocaleLowerCase('nb-NO').replace(/\s+/g, ' ');
        return this.serviceResources
            .filter((resource) => resource.Name)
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
