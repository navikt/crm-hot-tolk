public with sharing class HOT_SearchController {
    private static final Integer PAGE_SIZE = 5;

    private class SearchConfiguration {
        String objectType;
        String label;
        List<String> searchFields;
        List<String> displayFields;

        SearchConfiguration(String objectType, String label, List<String> searchFields, List<String> displayFields) {
            this.objectType = objectType;
            this.label = label;
            this.searchFields = searchFields;
            this.displayFields = displayFields;
        }
    }

    private static List<SearchConfiguration> getSearchConfigurations() {
        return new List<SearchConfiguration>{
            new SearchConfiguration(
                'ServiceAppointment',
                'Oppdrag',
                new List<String>{ 'HOT_FreelanceSubject__c', 'AppointmentNumber', 'Subject' },
                new List<String>{
                    'HOT_FreelanceSubject__c',
                    'AppointmentNumber',
                    'Status',
                    'SchedStartTime',
                    'SchedEndTime'
                }
            ),
            new SearchConfiguration(
                'Thread__c',
                'Samtaler',
                new List<String>{
                    'HOT_ServiceAppointment__r.HOT_FreelanceSubject__c',
                    'HOT_ServiceAppointment__r.Subject',
                    'HOT_ServiceAppointment__r.AppointmentNumber'
                },
                new List<String>{
                    'CRM_Thread_Type__c',
                    'HOT_ServiceAppointment__r.HOT_FreelanceSubject__c',
                    'HOT_ServiceAppointment__r.AppointmentNumber'
                }
            ),
            new SearchConfiguration(
                'ServiceResource',
                'Tjenesteressurser',
                new List<String>{ 'Name' },
                new List<String>{ 'Name' }
            )
        };
    }

    public class SearchResult {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public Map<String, Object> fields = new Map<String, Object>();

        public SearchResult(SObject record, List<String> displayFields) {
            id = (Id) record.get('Id');
            for (String field : displayFields) {
                fields.put(field, getFieldValue(record, field));
            }
        }
    }

    public class SearchCategory {
        @AuraEnabled
        public String objectType;
        @AuraEnabled
        public String label;
        @AuraEnabled
        public List<String> displayFields;
        @AuraEnabled
        public List<SearchResult> records = new List<SearchResult>();
        @AuraEnabled
        public Boolean hasMore;
        @AuraEnabled
        public Integer totalCount;
        @AuraEnabled
        public Id nextId;
    }

    @AuraEnabled(cacheable=true)
    public static List<SearchCategory> search(String searchTerm, List<String> objectTypes, Id afterId) {
        List<SearchConfiguration> configurations = getSearchConfigurations();
        Set<String> allowedTypes = new Set<String>();
        for (SearchConfiguration configuration : configurations) {
            allowedTypes.add(configuration.objectType);
        }
        if (objectTypes != null) {
            for (String objectType : objectTypes) {
                if (!allowedTypes.contains(objectType)) {
                    throw new AuraHandledException('Ugyldig søkekategori.');
                }
            }
        }
        if (afterId != null && (objectTypes == null || objectTypes.size() != 1)) {
            throw new AuraHandledException('Velg én søkekategori for å hente flere resultater.');
        }
        List<SearchCategory> categories = new List<SearchCategory>();
        if (String.isBlank(searchTerm) || searchTerm.trim().length() < 3) {
            return categories;
        }

        String pattern = '%' + searchTerm.trim().replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_') + '%';
        for (SearchConfiguration configuration : configurations) {
            if (objectTypes == null || objectTypes.contains(configuration.objectType)) {
                categories.add(searchCategory(configuration, pattern, afterId));
            }
        }
        return categories;
    }

    private static SearchCategory searchCategory(SearchConfiguration configuration, String pattern, Id afterId) {
        List<String> predicates = new List<String>();
        for (String field : configuration.searchFields) {
            predicates.add(field + ' LIKE :pattern');
        }
        String searchScope = ' FROM ' + configuration.objectType + ' WHERE (' + String.join(predicates, ' OR ') + ')';
        Map<String, Object> binds = new Map<String, Object>{
            'pattern' => pattern,
            'afterId' => afterId,
            'pageLimit' => PAGE_SIZE + 1
        };
        List<String> selectionFields = new List<String>();
        for (String field : configuration.displayFields) {
            selectionFields.add(field == 'Status' ? 'toLabel(Status)' : field);
        }
        String selection = 'SELECT Id, ' + String.join(selectionFields, ', ');
        String query =
            selection +
            searchScope +
            (afterId == null ? '' : ' AND Id > :afterId') +
            ' ORDER BY Id ASC LIMIT :pageLimit';
        List<SObject> matches = configuration.objectType == 'ServiceAppointment'
            ? searchAppointments(selection, searchScope, binds, afterId)
            : Database.queryWithBinds(query, binds, AccessLevel.USER_MODE);
        SearchCategory category = new SearchCategory();
        category.objectType = configuration.objectType;
        category.label = configuration.label;
        category.displayFields = configuration.displayFields;
        category.totalCount = Database.countQueryWithBinds(
            'SELECT COUNT()' + searchScope,
            binds,
            AccessLevel.USER_MODE
        );
        category.hasMore = matches.size() > PAGE_SIZE;
        if (category.hasMore) {
            matches.remove(PAGE_SIZE);
        }
        for (SObject match : matches) {
            category.records.add(new SearchResult(match, configuration.displayFields));
        }
        if (!category.records.isEmpty()) {
            category.nextId = category.records[category.records.size() - 1].id;
        }
        return category;
    }

    private static List<SObject> searchAppointments(
        String selection,
        String searchScope,
        Map<String, Object> binds,
        Id afterId
    ) {
        Datetime nowValue = System.now();
        binds.put('nowValue', nowValue);
        Datetime afterStart;
        Integer firstGroup = 0;
        if (afterId != null) {
            List<SObject> cursors = Database.queryWithBinds(
                'SELECT EarliestStartTime FROM ServiceAppointment WHERE Id = :afterId',
                binds,
                AccessLevel.USER_MODE
            );
            if (cursors.isEmpty()) {
                throw new AuraHandledException('Søkeresultatet er endret. Søk på nytt.');
            }
            afterStart = (Datetime) cursors[0].get('EarliestStartTime');
            binds.put('afterStart', afterStart);
            firstGroup = afterStart == null ? 2 : (afterStart >= nowValue ? 0 : 1);
        }
        List<SObject> matches = new List<SObject>();
        for (Integer groupIndex = firstGroup; groupIndex < 3 && matches.size() <= PAGE_SIZE; groupIndex++) {
            String scope = groupIndex == 0
                ? ' AND EarliestStartTime >= :nowValue'
                : (groupIndex == 1 ? ' AND EarliestStartTime < :nowValue' : ' AND EarliestStartTime = NULL');
            if (afterId != null && groupIndex == firstGroup) {
                scope += groupIndex == 2
                    ? ' AND Id > :afterId'
                    : ' AND (EarliestStartTime ' +
                      (groupIndex == 0 ? '>' : '<') +
                      ' :afterStart OR (EarliestStartTime = :afterStart AND Id > :afterId))';
            }
            String ordering = groupIndex == 2
                ? 'Id ASC'
                : 'EarliestStartTime ' + (groupIndex == 0 ? 'ASC' : 'DESC') + ', Id ASC';
            binds.put('pageLimit', PAGE_SIZE + 1 - matches.size());
            matches.addAll(
                Database.queryWithBinds(
                    selection + searchScope + scope + ' ORDER BY ' + ordering + ' LIMIT :pageLimit',
                    binds,
                    AccessLevel.USER_MODE
                )
            );
        }
        return matches;
    }

    private static Object getFieldValue(SObject record, String fieldPath) {
        List<String> parts = fieldPath.split('\\.');
        for (Integer i = 0; i < parts.size() - 1; i++) {
            record = record.getSObject(parts[i]);
            if (record == null) {
                return null;
            }
        }
        return record.get(parts[parts.size() - 1]);
    }
}
