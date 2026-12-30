public without sharing class HOT_ServiceAppointmentNotification {
    Map<String, CustomNotificationType> customNotificationTypeByName;
    List<ServiceAppointment> originalSaList;
    Map<Id, ServiceAppointment> oldSAMap;
    Map<Id, ServiceAppointment> updatedSAMap;
    Map<Id, Id> accountIdByUSerIdMap;
    Map<Id, Id> userIdByAccountIdMap;
    Map<Id, WorkOrder> workOrderMap;
    Map<Id, Map<Id, ServiceAppointment>> serviceAppointmentByWorkOrderIdMap;
    Map<Id, String> interpreterNamesByWorkOrderIdMap;
    Map<Id, ServiceResource> serviceResourceMap;
    private static Set<Id> serviceProviderUserIds;

    private static void handleException(Exception e) {
        LoggerUtility logger = new LoggerUtility();
        logger.exception(e, CRM_ApplicationDomain.Domain.HOT);
        logger.publishSynch();
    }

    public static void newServiceAppointmentMessageNotification(
        List<HOT_ServiceAppointmentMessage__c> messages,
        List<AssignedResource> assignedResources
    ) {
        String title = 'Ny beskjed fra formidler';

        List<HOT_Notification__c> notifications = new List<HOT_Notification__c>();
        List<HOT_Notification__c> pushNotifications = new List<HOT_Notification__c>();
        List<HOT_Notification__c> smsNotifications = new List<HOT_Notification__c>();
        Map<Id, ServiceResource> resourcesById = new Map<Id, ServiceResource>();

        for (HOT_ServiceAppointmentMessage__c message : messages) {
            Set<Id> notifiedAssignedResources = new Set<Id>();
            for (AssignedResource assignedResource : assignedResources) {
                ServiceAppointment serviceAppointment = assignedResource.ServiceAppointment;
                if (
                    (message.Request__c == null || message.Request__c != serviceAppointment.HOT_Request__c) &&
                    (message.WorkOrder__c == null ||
                    message.WorkOrder__c != serviceAppointment.HOT_WorkOrderID__c)
                ) {
                    continue;
                }

                if (notifiedAssignedResources.contains(assignedResource.ServiceAppointmentId)) {
                    continue;
                }
                notifiedAssignedResources.add(assignedResource.ServiceAppointmentId);

                ServiceResource resource = assignedResource.ServiceResource;
                resourcesById.put(assignedResource.ServiceResourceId, resource);
                String channel = resource.HOT_NotificationChannel__c;
                String text =
                    'Formidler har gitt deg en beskjed angående et oppdrag du er tildelt. ' +
                    serviceAppointment.AppointmentNumber;
                String smsText = text;
                smsText += '\n\nFor mer informasjon, se tolkebestilling.nav.no. Du kan ikke svare på denne meldingen.';
                smsText += '\nMvh tolketjenesten i Nav';
                HOT_Notification__c notification = new HOT_Notification__c();
                notification.HOT_ServiceResource__c = assignedResource.ServiceResourceId;
                notification.HOT_NotificationChannel__c = channel;
                notification.HOT_Subject__c = title;
                notification.HOT_NotificationText__c = channel == 'SMS' ? smsText : text;
                notification.HOT_RelatedObject__c = assignedResource.ServiceAppointmentId;
                notification.HOT_RelatedObjectType__c = 'serviceAppointment';
                notifications.add(notification);

                if (channel == 'Push-varsel i appen') {
                    pushNotifications.add(notification);
                } else if (channel == 'SMS') {
                    smsNotifications.add(notification);
                } else {
                    handleException(
                        new ServiceAppointmentMessageNotificationException(
                            'Missing notification channel for ServiceResource ' + assignedResource.ServiceResourceId
                        )
                    );
                }
            }
        }

        if (!pushNotifications.isEmpty()) {
            CustomNotificationType notificationType = getCustomNotificationType('HOT_NotifyInterpreter');
            for (HOT_Notification__c notificationRecord : pushNotifications) {
                ServiceResource resource = resourcesById.get(notificationRecord.HOT_ServiceResource__c);
                if (resource.RelatedRecordId == null) {
                    handleException(
                        new ServiceAppointmentMessageNotificationException(
                            'Missing user for ServiceResource ' + notificationRecord.HOT_ServiceResource__c
                        )
                    );
                    continue;
                }
                Id serviceAppointmentId = Id.valueOf(notificationRecord.HOT_RelatedObject__c);
                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle(notificationRecord.HOT_Subject__c);
                notification.setBody(notificationRecord.HOT_NotificationText__c);
                if (resource.HOT_IsEmployedInterpreter__c != true) {
                    notification.setTargetPageRef(getTargetPageRefInterpreter('my', serviceAppointmentId));
                }
                notification.setNotificationTypeId(notificationType.Id);
                notification.setTargetId(serviceAppointmentId);
                HOT_NotificationHandler.sendNotification(
                    notification,
                    new Set<String>{ String.valueOf(resource.RelatedRecordId) },
                    new ServiceAppointment(Id = serviceAppointmentId)
                );
            }
        }
        if (!smsNotifications.isEmpty()) {
            HOT_ReminderSMSService.sendSMSOnServiceAppointmentMessage(smsNotifications);
        }

        try {
            HOT_NotificationCentreController.createNotification(notifications);
        } catch (Exception e) {
            handleException(e);
        }
    }

    private class ServiceAppointmentMessageNotificationException extends Exception {
    }

    public static void resourceServiceAppointmentChanged(
        List<ServiceAppointment> serviceAppointments,
        Map<Id, sObject> triggerOldMap
    ) {
        HOT_ServiceAppointmentNotification sAN = new HOT_ServiceAppointmentNotification(
            serviceAppointments,
            (Map<Id, ServiceAppointment>) triggerOldMap
        );

        for (ServiceAppointment serviceAppointment : serviceAppointments) {
            ServiceAppointment oldServiceAppointment = (ServiceAppointment) triggerOldMap.get(serviceAppointment.Id);
            // Varsel ved tildelt tolk eller udekket + Varsel ved medtolk lagt til på flertolksoppdrag
            if (
                serviceAppointment.HOT_AssignedResourceId__c != null &&
                oldServiceAppointment.Status != serviceAppointment.Status &&
                serviceAppointment.Status == 'Dispatched'
            ) {
                Set<String> interpreterRecipients = new Set<String>{ serviceAppointment.HOT_AssignedResourceId__c };
                saN.resourceAdded(
                    saN.getCustomNotificationTypeByName('HOT_Service_Appointment_Changed'),
                    serviceAppointment.Id,
                    interpreterRecipients
                );
                saN.notifyInterpretersOnCoInterpreterAdded(serviceAppointment);
            }

            // Varsel ved endring av tolk
            if (
                serviceAppointment.HOT_AssignedResourceId__c != null &&
                oldServiceAppointment.HOT_AssignedResourceId__c != null &&
                serviceAppointment.HOT_AssignedResourceId__c != oldServiceAppointment.HOT_AssignedResourceId__c &&
                serviceAppointment.Status == 'Dispatched'
            ) {
                Set<String> interpreterRecipients = new Set<String>{ serviceAppointment.HOT_AssignedResourceId__c };
                saN.resourceAdded(
                    saN.getCustomNotificationTypeByName('HOT_Service_Appointment_Changed'),
                    serviceAppointment.Id,
                    interpreterRecipients
                );

                saN.notifyUserOnChangedResource(serviceAppointment);
                saN.notifyInterpretersOnChangedResource(serviceAppointment);
            }

            if (oldServiceAppointment.HOT_AssignedResourceId__c != null) {
                Set<String> recipients = new Set<String>{ oldServiceAppointment.HOT_AssignedResourceId__c };

                // Varsel ved avlyst av bruker
                if (
                    serviceAppointment.Status == 'Canceled' &&
                    oldServiceAppointment.Status != 'Canceled' &&
                    serviceAppointment.HOT_ServiceResource__c == oldServiceAppointment.HOT_ServiceResource__c &&
                    oldServiceAppointment.Status != 'Scheduled' &&
                    recipients != null &&
                    !recipients.contains(serviceAppointment.LastModifiedById) &&
                    serviceAppointment.HOT_CancelComment__c == null
                ) {
                    saN.canceledByUser(
                        saN.getCustomNotificationTypeByName('HOT_Service_Appointment_Changed'),
                        serviceAppointment,
                        oldServiceAppointment.HOT_ServiceResource__c,
                        recipients
                    );
                }

                // Varsel ved endring av tidspunkt
                if (
                    (serviceAppointment.EarliestStartTime != oldServiceAppointment.EarliestStartTime ||
                    serviceAppointment.DueDate != oldServiceAppointment.DueDate) &&
                    serviceAppointment.HOT_ServiceResource__c == oldServiceAppointment.HOT_ServiceResource__c &&
                    serviceAppointment.Status != 'Scheduled' &&
                    serviceAppointment.EarliestStartTime != null &&
                    oldServiceAppointment.DueDate != null
                ) {
                    saN.timeChanged(
                        saN.getCustomNotificationTypeByName('HOT_Service_Appointment_Changed'),
                        serviceAppointment.Id,
                        recipients
                    );
                }

                // Varsel ved endring av adresse
                if (
                    serviceAppointment.HOT_AddressFormated__c != oldServiceAppointment.HOT_AddressFormated__c &&
                    serviceAppointment.HOT_ServiceResource__c == oldServiceAppointment.HOT_ServiceResource__c &&
                    serviceAppointment.Status == 'Dispatched' &&
                    serviceAppointment.SchedStartTime >= Date.today()
                ) {
                    saN.addressChanged(
                        saN.getCustomNotificationTypeByName('HOT_Service_Appointment_Changed'),
                        serviceAppointment.Id,
                        recipients
                    );
                }

                // Varsel ved fjerning av tolk + varsel til medtolk av tolken er tatt av
                if (
                    (oldServiceAppointment.Status == 'Completed' ||
                    oldServiceAppointment.Status == 'Dispatched' ||
                    oldServiceAppointment.Status == 'In Progress') &&
                    (serviceAppointment.Status == null ||
                    serviceAppointment.Status == 'Scheduled' ||
                    serviceAppointment.Status == 'None') &&
                    serviceAppointment.HOT_CanceledByInterpreter__c == false
                ) {
                    saN.resourceChanged(
                        saN.getCustomNotificationTypeByName('HOT_Service_Appointment_Changed'),
                        serviceAppointment.Id,
                        recipients
                    );
                    saN.notifyInterpretersOnCoInterpreterRemoved(serviceAppointment);
                }

                // Varsel til medtolk når tolk tar seg av
                if (
                    (oldServiceAppointment.Status == 'Completed' ||
                    oldServiceAppointment.Status == 'Dispatched' ||
                    oldServiceAppointment.Status == 'In Progress') &&
                    (serviceAppointment.Status == null ||
                    serviceAppointment.Status == 'Scheduled' ||
                    serviceAppointment.Status == 'None') &&
                    oldServiceAppointment.HOT_CanceledByInterpreter__c == false &&
                    serviceAppointment.HOT_CanceledByInterpreter__c == true
                ) {
                    saN.notifyInterpretersOnCoInterpreterRemoved(serviceAppointment);
                }

                // Varsel ved endring av skjermtolk/oppmøtetolk
                if (
                    serviceAppointment.HOT_IsScreenInterpreterNew__c !=
                    oldServiceAppointment.HOT_IsScreenInterpreterNew__c &&
                    serviceAppointment.Status != 'Scheduled'
                ) {
                    String isScreenInterpreterString = serviceAppointment.HOT_IsScreenInterpreterNew__c
                        ? 'skjermtolk'
                        : 'oppmøtetolk';
                    saN.screenInterpreterChanged(
                        saN.getCustomNotificationTypeByName('HOT_Service_Appointment_Changed'),
                        serviceAppointment.Id,
                        recipients,
                        isScreenInterpreterString
                    );
                }
            }
        }
    }

    public static void notifyDispatcherOnExpiredServiceProviderAcceptTime(
        List<ServiceAppointment> serviceAppointments
    ) {
        if (serviceAppointments.isEmpty()) {
            return;
        }
        List<Id> queueIds = new List<Id>();
        for (ServiceAppointment serviceAppointment : serviceAppointments) {
            queueIds.add(serviceAppointment.OwnerId);
        }
        Map<Id, Id> groupByQueue = HOT_NotificationHandler.getGroupIdByQueueId(queueIds);
        CustomNotificationType notificationType = getCustomNotificationType('HOT_NotifyDispatcher');
        for (ServiceAppointment serviceAppointment : serviceAppointments) {
            Set<String> recipients = new Set<String>{ (String) groupByQueue.get(serviceAppointment.OwnerId) };
            Messaging.CustomNotification notification = HOT_NotificationHandler.prepareNotification(
                'Tjenesteleverandør: Frist utløpt - ' + serviceAppointment.AppointmentNumber,
                'Fristen for tjenesteleverandøren til å akseptere oppdraget ' +
                    serviceAppointment.AppointmentNumber +
                    ' er utløpt.\n\n' +
                    serviceAppointment.Subject +
                    '\nsom starter ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm'),
                notificationType.Id,
                serviceAppointment.Id
            );
            HOT_NotificationHandler.sendNotification(notification, recipients, serviceAppointment);
        }
    }

    public static void dispatcherServiceAppointmentChanged(
        List<ServiceAppointment> serviceAppointments,
        Map<Id, sObject> triggerOldMap
    ) {
        HOT_ServiceAppointmentNotification sAN = new HOT_ServiceAppointmentNotification(
            serviceAppointments,
            (Map<Id, ServiceAppointment>) triggerOldMap
        );

        List<Id> queueIds = new List<Id>();
        List<Id> workOrderLineItemIds = new List<Id>();
        for (ServiceAppointment serviceAppointment : serviceAppointments) {
            queueIds.add(serviceAppointment.OwnerId);
            workOrderLineItemIds.add(serviceAppointment.HOT_WorkOrderLineItem__c);
        }
        Map<Id, Id> groupByQueue = HOT_NotificationHandler.getGroupIdByQueueId(queueIds);
        // !Annul
        Set<String> workOrderLineItemtatusesOfInterest = new Set<String>{
            'New',
            'Scheduled',
            'Dispatched',
            'In Progress',
            'Completed',
            'Partially Complete',
            'Cannot Complete',
            'Canceled'
        };
        Map<Id, WorkOrderLineItem> workOrderLineItems = new Map<Id, WorkOrderLineItem>(
            [
                SELECT Id, Status
                FROM WorkOrderLineItem
                WHERE Id IN :workOrderLineItemIds AND Status IN :workOrderLineItemtatusesOfInterest
            ]
        );

        CustomNotificationType notifyDispatcherNotificationType = saN.getCustomNotificationTypeByName(
            'HOT_NotifyDispatcher'
        );
        List<HOT_Notification__c> notificationsToInsert = new List<HOT_Notification__c>();
        for (ServiceAppointment serviceAppointment : serviceAppointments) {
            Boolean isEmployedInterpreter = serviceAppointment.HOT_IsEmployedInterpreter__c;
            ServiceAppointment oldServiceAppointment = (ServiceAppointment) triggerOldMap.get(serviceAppointment.Id);

            Set<String> recipients = new Set<String>{ (String) groupByQueue.get(serviceAppointment.OwnerId) };

            // Varsel ved tolk tar seg av
            if (
                oldServiceAppointment.HOT_CanceledByInterpreter__c == false &&
                serviceAppointment.HOT_CanceledByInterpreter__c == true
            ) {
                NotificationContent content = getResourceCanceledContent(serviceAppointment, oldServiceAppointment);
                if (isEmployedInterpreter) {
                    notifyDispatcher(notifyDispatcherNotificationType, serviceAppointment, recipients, content);
                } else {
                    notificationsToInsert.addAll(notifyServiceProvider(serviceAppointment, content));
                }
            }

            // Varsel ved avlyst på vegne av bruker
            if (serviceAppointment.Status == 'Canceled' && oldServiceAppointment.Status != 'Canceled') {
                NotificationContent content = getCanceledByUserContent(serviceAppointment);
                if (isEmployedInterpreter) {
                    notifyDispatcher(notifyDispatcherNotificationType, serviceAppointment, recipients, content);
                } else {
                    notificationsToInsert.addAll(notifyServiceProvider(serviceAppointment, content));
                }
            }
        }
        if (!notificationsToInsert.isEmpty()) {
            insert notificationsToInsert;
        }
    }

    // Varsler TL-formidler når Nav-formidler endrer tid, tolkemetode eller adresse på et akseptert oppdrag
    public static void notifyServiceProviderOnNavChanges(
        List<ServiceAppointment> serviceAppointments,
        Map<Id, sObject> triggerOldMap
    ) {
        try {
            List<HOT_Notification__c> notifications = new List<HOT_Notification__c>();
            for (ServiceAppointment serviceAppointment : serviceAppointments) {
                ServiceAppointment oldServiceAppointment = (ServiceAppointment) triggerOldMap.get(
                    serviceAppointment.Id
                );
                if (
                    serviceAppointment.HOT_TjenesteleverandorStatus__c != 'Accepted' ||
                    serviceAppointment.HOT_TLDispatcher__c == null
                ) {
                    continue;
                }
                String changeText = getNavChangeText(serviceAppointment, oldServiceAppointment);
                if (String.isNotBlank(changeText)) {
                    notifications.addAll(
                        notifyServiceProvider(
                            serviceAppointment,
                            new NotificationContent(
                                'Nav har gjort endring på oppdraget ' + serviceAppointment.AppointmentNumber,
                                changeText
                            )
                        )
                    );
                }
            }
            if (!notifications.isEmpty() && isCurrentUserNavDispatcher()) {
                insert notifications;
            }
        } catch (Exception e) {
            handleException(e);
        }
    }

    private static Boolean isCurrentUserNavDispatcher() {
        User currentUser = [SELECT Profile.Name FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        return currentUser.Profile.Name == 'HOT Tolk Formidler';
    }

    private static String getNavChangeText(
        ServiceAppointment serviceAppointment,
        ServiceAppointment oldServiceAppointment
    ) {
        List<String> changes = new List<String>();
        if (isPlannedTimeChanged(serviceAppointment, oldServiceAppointment)) {
            changes.add(
                'Tidspunktet ble endret til ' +
                formatPlannedTime(serviceAppointment.SchedStartTime, serviceAppointment.SchedEndTime)
            );
        }
        addFieldChange(
            changes,
            'Tolkemetode',
            serviceAppointment.HOT_WorkTypeName__c,
            oldServiceAppointment.HOT_WorkTypeName__c
        );
        // Adressen er lengst og står sist, slik at det er den som eventuelt kortes ned
        addFieldChange(
            changes,
            'Adressen',
            serviceAppointment.HOT_AddressFormated__c,
            oldServiceAppointment.HOT_AddressFormated__c
        );

        String changeText = String.join(changes, '\n');
        Integer maxLength = 255;
        return changeText.length() > maxLength ? changeText.substring(0, maxLength - 1) + '…' : changeText;
    }

    private static void addFieldChange(List<String> changes, String label, String newValue, String oldValue) {
        if ((newValue ?? '') == (oldValue ?? '')) {
            return;
        }
        changes.add(label + (String.isBlank(newValue) ? ' ble fjernet' : ' ble endret til ' + newValue));
    }

    private static Boolean isPlannedTimeChanged(
        ServiceAppointment serviceAppointment,
        ServiceAppointment oldServiceAppointment
    ) {
        if (
            serviceAppointment.SchedStartTime == null ||
            serviceAppointment.SchedEndTime == null ||
            (serviceAppointment.SchedStartTime == oldServiceAppointment.SchedStartTime &&
            serviceAppointment.SchedEndTime == oldServiceAppointment.SchedEndTime)
        ) {
            return false;
        }
        if (
            serviceAppointment.EarliestStartTime != oldServiceAppointment.EarliestStartTime ||
            serviceAppointment.DueDate != oldServiceAppointment.DueDate
        ) {
            return true;
        }
        // HOT_ServiceAppointmentHandler overskriver planlagt tid ved registrering av faktisk tid og ved status None
        Boolean isActualTimeChanged =
            serviceAppointment.ActualStartTime != oldServiceAppointment.ActualStartTime ||
            serviceAppointment.ActualEndTime != oldServiceAppointment.ActualEndTime;
        Boolean isResetToNone =
            serviceAppointment.Status == 'None' &&
            serviceAppointment.Status != oldServiceAppointment.Status;
        return !isActualTimeChanged && !isResetToNone;
    }

    private static String formatPlannedTime(Datetime startTime, Datetime endTime) {
        String timeZone = 'Europe/Oslo';
        String startDate = startTime.format('dd.MM.yyyy', timeZone);
        String endDate = endTime.format('dd.MM.yyyy', timeZone);
        String startText = startDate + ' ' + startTime.format('HH.mm', timeZone);
        String endText = endTime.format('HH.mm', timeZone);
        return startDate == endDate ? startText + '–' + endText : startText + ' – ' + endDate + ' ' + endText;
    }

    private class NotificationContent {
        String title;
        String body;

        NotificationContent(String title, String body) {
            this.title = title;
            this.body = body;
        }
    }

    private static NotificationContent getResourceCanceledContent(
        ServiceAppointment serviceAppointment,
        ServiceAppointment oldServiceAppointment
    ) {
        ServiceResource oldResource = [
            SELECT Name
            FROM ServiceResource
            WHERE Id = :oldServiceAppointment.HOT_ServiceResource__c
            LIMIT 1
        ];
        String title = 'Tolk tar seg av: ' + '\n' + serviceAppointment.AppointmentNumber;
        String body =
            'Tolk ' +
            oldResource.Name +
            ' meldte seg av\n' +
            serviceAppointment.AppointmentNumber +
            ' den ' +
            Datetime.now().format('d.M.yyyy HH:mm') +
            ',\n\n' +
            serviceAppointment.Subject +
            '\nsom starter ' +
            serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm');
        return new NotificationContent(title, body);
    }

    private static void notifyDispatcher(
        CustomNotificationType notificationType,
        ServiceAppointment serviceAppointment,
        Set<String> recipients,
        NotificationContent content
    ) {
        Messaging.CustomNotification notification = new Messaging.CustomNotification();
        notification.setTitle(content.title);
        notification.setBody(content.body);
        notification.setNotificationTypeId(notificationType.Id);
        notification.setTargetId(serviceAppointment.Id);

        HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
    }

    private static NotificationContent getCanceledByUserContent(ServiceAppointment serviceAppointment) {
        String title =
            serviceAppointment.AppointmentNumber +
            ' - ' +
            serviceAppointment.EarliestStartTime?.format('d.M.yyyy') +
            ' - ' +
            ' Avlyst';
        String body =
            'Oppdraget ' +
            serviceAppointment.AppointmentNumber +
            ' som skulle vært gjennomført ' +
            serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
            ' er avlyst.';
        return new NotificationContent(title, body);
    }

    private static List<HOT_Notification__c> notifyServiceProvider(
        ServiceAppointment serviceAppointment,
        NotificationContent content
    ) {
        Set<Id> recipientIds = new Set<Id>();
        if (serviceAppointment.HOT_TLDispatcher__c != null) {
            recipientIds.add(serviceAppointment.HOT_TLDispatcher__c);
        } else {
            if (serviceProviderUserIds == null) {
                serviceProviderUserIds = new Set<Id>();
                for (GroupMember member : [
                    SELECT UserOrGroupId
                    FROM GroupMember
                    WHERE Group.DeveloperName = 'HOT_Tolk_Tjenesteleverandor' AND Group.Type = 'Regular'
                ]) {
                    if (member.UserOrGroupId.getSObjectType() == User.SObjectType) {
                        serviceProviderUserIds.add(member.UserOrGroupId);
                    }
                }
            }
            recipientIds.addAll(serviceProviderUserIds);
        }
        List<HOT_Notification__c> notifications = new List<HOT_Notification__c>();
        for (Id recipientId : recipientIds) {
            HOT_Notification__c notification = new HOT_Notification__c();
            notification.HOT_Subject__c = content.title;
            notification.HOT_NotificationText__c = content.body;
            notification.HOT_RelatedObject__c = serviceAppointment.Id;
            notification.HOT_RelatedObjectType__c = 'serviceAppointment';
            notification.Tjenesteleverandor__c = recipientId;
            notifications.add(notification);
        }
        return notifications;
    }

    public void canceledByUser(
        CustomNotificationType notificationType,
        ServiceAppointment serviceAppointment,
        Id srId,
        Set<String> recipients
    ) {
        ServiceResource serviceResource = this.getServiceResourceMap().get(srId);
        if (serviceResource == null) {
            return;
        }
        //creating notification object list
        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();
        if (
            serviceResource.HOT_NotificationChannel__c.contains('Push') ||
            serviceAppointment.HOT_IsEmployedInterpreter__c
        ) {
            Messaging.CustomNotification notification = new Messaging.CustomNotification();
            notification.setTitle(
                serviceAppointment.AppointmentNumber +
                    ' - ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy') +
                    ' - ' +
                    ' Avlyst'
            );
            notification.setBody(
                'Oppdraget ' +
                    serviceAppointment.AppointmentNumber +
                    ' som skulle vært gjennomført ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' er avlyst.'
            );
            notification.setNotificationTypeId(notificationType.Id);
            notification.setTargetId(serviceAppointment.Id);

            HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
            if (serviceAppointment.HOT_ServiceResource__c == null) {
                return;
            }
            HOT_Notification__c newNotification = new HOT_Notification__c();
            newNotification.HOT_ServiceResource__c = serviceResource.Id;
            newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
            newNotification.HOT_Subject__c =
                serviceAppointment.AppointmentNumber +
                ' - ' +
                serviceAppointment.EarliestStartTime?.format('d.M.yyyy') +
                ' - ' +
                ' Avlyst';
            newNotification.HOT_NotificationText__c =
                'Oppdraget ' +
                serviceAppointment.AppointmentNumber +
                ' som skulle vært gjennomført ' +
                serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                ' er avlyst.';
            newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
            newNotification.HOT_RelatedObjectType__c = 'noServiceAppointment';

            notificationList.add(newNotification);
        } else {
            //creating notification object
            if (serviceAppointment.HOT_ServiceResource__c == null) {
                return;
            }
            HOT_Notification__c newNotification = new HOT_Notification__c();
            newNotification.HOT_ServiceResource__c = serviceResource.Id;
            newNotification.HOT_NotificationChannel__c = 'SMS';
            newNotification.HOT_Subject__c =
                'INFO ' +
                serviceAppointment.AppointmentNumber +
                ' ' +
                serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                ' - ' +
                serviceAppointment.DueDate?.format('HH:mm') +
                ' er avlyst.';
            newNotification.HOT_NotificationText__c =
                'For mer informasjon, se tolkebestilling.nav.no.\n' +
                'Du kan ikke svare på denne meldingen.\n' +
                'Mvh tolketjenesten i Nav';
            newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
            newNotification.HOT_RelatedObjectType__c = 'noServiceAppointment';

            notificationList.add(newNotification);

            HOT_ReminderSMSService.sendSMSToInterpreterOnCanceledByUser(
                new Set<Id>{ serviceAppointment.Id },
                new Set<Id>{ srId }
            );
        }
        //inserting notifications
        try {
            HOT_NotificationCentreController.createNotification(notificationList);
        } catch (Exception e) {
            handleException(e);
        }
    }

    public void timeChanged(CustomNotificationType notificationType, Id saId, Set<String> recipients) {
        ServiceAppointment serviceAppointment = this.getUpdatedSAMap().get(saId);
        //creating notification object list
        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();

        if (serviceAppointment?.HOT_ServiceResource__r?.HOT_NotificationChannel__c != null) {
            if (
                serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_IsEmployedInterpreter__c
            ) {
                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle(
                    serviceAppointment.AppointmentNumber +
                        ' - ' +
                        serviceAppointment.EarliestStartTime?.format('d.M.yyyy') +
                        ' - ' +
                        'endret tidspunkt'
                );
                notification.setBody(
                    'Nytt tidspunkt er ' +
                        serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                        ' - ' +
                        serviceAppointment.DueDate?.format('HH:mm')
                );
                if (!serviceAppointment.HOT_IsEmployedInterpreter__c) {
                    String targetPageRef = getTargetPageRefInterpreter('my', serviceAppointment.Id);
                    notification.setTargetPageRef(targetPageRef);
                }
                //String targetPageRef = getTargetPageRefInterpreter('interested', getHARs(serviceAppointment.Id));
                notification.setNotificationTypeId(notificationType.Id);
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c =
                    serviceAppointment.AppointmentNumber +
                    ' - ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy') +
                    ' - ' +
                    'endret tidspunkt';
                newNotification.HOT_NotificationText__c =
                    'Nytt tidspunkt er ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    serviceAppointment.DueDate?.format('HH:mm');
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            } else {
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'SMS';
                newNotification.HOT_Subject__c =
                    'INFO ' +
                    serviceAppointment.AppointmentNumber +
                    ' har endret tidspunkt.';
                newNotification.HOT_NotificationText__c =
                    'Ny tid er: ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    serviceAppointment.DueDate?.format('HH:mm') +
                    '\nFor mer informasjon, se tolkebestilling.nav.no.\n' +
                    'Du kan ikke svare på denne meldingen.\n' +
                    'Mvh tolketjenesten i Nav';
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);

                HOT_ReminderSMSService.sendSMSToInterpreterOnTimeChanged(new Set<Id>{ serviceAppointment.Id });
            }
        }
        //inserting notifications
        try {
            HOT_NotificationCentreController.createNotification(notificationList);
        } catch (Exception e) {
            handleException(e);
        }
    }

    public void addressChanged(CustomNotificationType notificationType, Id saId, Set<String> recipients) {
        ServiceAppointment serviceAppointment = this.getUpdatedSAMap().get(saId);

        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();

        if (serviceAppointment?.HOT_ServiceResource__r?.HOT_NotificationChannel__c != null) {
            if (
                serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_IsEmployedInterpreter__c
            ) {
                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle(
                    serviceAppointment.AppointmentNumber +
                        ' - ' +
                        serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                        ' - ' +
                        'endret adresse'
                );
                notification.setBody('Ny adresse er ' + serviceAppointment.HOT_AddressFormated__c);
                if (!serviceAppointment.HOT_IsEmployedInterpreter__c) {
                    String targetPageRef = getTargetPageRefInterpreter('my', serviceAppointment.Id);
                    notification.setTargetPageRef(targetPageRef);
                }
                //String targetPageRef = getTargetPageRefInterpreter('interested', getHARs(serviceAppointment.Id));
                notification.setNotificationTypeId(notificationType.Id);
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c =
                    serviceAppointment.AppointmentNumber +
                    ' - ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    'endret adresse';
                newNotification.HOT_NotificationText__c = 'Ny adresse er ' + serviceAppointment.HOT_AddressFormated__c;
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            } else {
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'SMS';
                newNotification.HOT_Subject__c =
                    'INFO\n' +
                    serviceAppointment.AppointmentNumber +
                    ' ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    serviceAppointment.DueDate?.format('HH:mm') +
                    ' har endret adresse.';
                newNotification.HOT_NotificationText__c =
                    'For mer informasjon, se tolkebestilling.nav.no.\n' +
                    'Du kan ikke svare på denne meldingen.\n' +
                    'Mvh tolketjenesten i Nav';
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
                HOT_ReminderSMSService.sendSMSToInterpreterOnAddressChanged(new Set<Id>{ serviceAppointment.Id });
            }
        }
        //inserting notifications
        try {
            HOT_NotificationCentreController.createNotification(notificationList);
        } catch (Exception e) {
            handleException(e);
        }
    }

    public void resourceAdded(CustomNotificationType notificationType, Id saId, Set<String> recipients) {
        Set<Id> saSMS = new Set<Id>();
        ServiceAppointment serviceAppointment = this.getUpdatedSAMap().get(saId);
        //creating notification object list
        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();

        if (serviceAppointment?.HOT_ServiceResource__r?.HOT_NotificationChannel__c != null) {
            if (
                serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_IsEmployedInterpreter__c
            ) {
                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle('Du er tildelt oppdraget ' + serviceAppointment.AppointmentNumber);
                notification.setBody(
                    'Tidspunkt for oppdraget er ' +
                        serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                        ' - ' +
                        serviceAppointment.DueDate?.format('HH:mm') +
                        '.'
                );
                if (!serviceAppointment.HOT_IsEmployedInterpreter__c) {
                    String targetPageRef = getTargetPageRefInterpreter('my', serviceAppointment.Id);
                    notification.setTargetPageRef(targetPageRef);
                }
                //String targetPageRef = getTargetPageRefInterpreter('interested', getHARs(serviceAppointment.Id));
                notification.setNotificationTypeId(notificationType.Id);
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c = 'Du er tildelt oppdraget ' + serviceAppointment.AppointmentNumber;
                newNotification.HOT_NotificationText__c =
                    'Tidspunkt for oppdraget er ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    serviceAppointment.DueDate?.format('HH:mm') +
                    '.';
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            } else {
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'SMS';
                newNotification.HOT_Subject__c =
                    'INFO\n Du er tildelt oppdraget ' + serviceAppointment.AppointmentNumber;
                newNotification.HOT_NotificationText__c =
                    'Dato: ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    serviceAppointment.DueDate?.format('HH:mm') +
                    '.\n';
                newNotification.HOT_NotificationText__c +=
                    '\nFor mer informasjon, se tolkebestilling.nav.no.\n' +
                    'Du kan ikke svare på denne meldingen.\n' +
                    'Mvh tolketjenesten i Nav';
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
                HOT_ReminderSMSService.sendSMSToInterpreterOnAddedOrChanged(new Set<Id>{ serviceAppointment.Id });
            }
        }
        //inserting notifications
        try {
            HOT_NotificationCentreController.createNotification(notificationList);
        } catch (Exception e) {
            handleException(e);
        }
        if (saSMS.size() > 0) {
            HOT_ReminderSMSService.sendSMSToInterpreterOnAddedOrChanged(saSMS);
        }
    }

    public void resourceChanged(CustomNotificationType notificationType, Id saId, Set<String> recipients) {
        ServiceAppointment serviceAppointment = this.getUpdatedSAMap().get(saId);
        //creating notification object list
        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();

        if (serviceAppointment?.HOT_ServiceResource__r?.HOT_NotificationChannel__c != null) {
            if (
                serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_IsEmployedInterpreter__c
            ) {
                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle(
                    serviceAppointment.AppointmentNumber +
                        ' - ' +
                        serviceAppointment.EarliestStartTime?.format('d.M.yyyy') +
                        ' - ' +
                        'Tatt av oppdraget'
                );
                notification.setBody(
                    'Du er tatt av oppdraget ' +
                        serviceAppointment.AppointmentNumber +
                        ' som skulle starte ' +
                        serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm')
                );
                if (!serviceAppointment.HOT_IsEmployedInterpreter__c) {
                    String targetPageRef = getTargetPageRefInterpreter('interested', serviceAppointment.Id);
                    notification.setTargetPageRef(targetPageRef);
                }
                //String targetPageRef = getTargetPageRefInterpreter('interested', getHARs(serviceAppointment.Id));
                notification.setNotificationTypeId(notificationType.Id);
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c =
                    serviceAppointment.AppointmentNumber +
                    ' - ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy') +
                    ' - ' +
                    'Tatt av oppdraget';
                newNotification.HOT_NotificationText__c =
                    'Du er tatt av oppdraget ' +
                    serviceAppointment.AppointmentNumber +
                    ' som skulle starte ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm');
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'noServiceAppointment';

                notificationList.add(newNotification);
            } else {
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'SMS';
                newNotification.HOT_Subject__c = 'INFO Du er tatt av oppdraget ' + serviceAppointment.AppointmentNumber;
                newNotification.HOT_NotificationText__c =
                    'Dato: ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    serviceAppointment.DueDate?.format('HH:mm') +
                    '.\n';
                newNotification.HOT_NotificationText__c +=
                    'For mer informasjon, se tolkebestilling.nav.no.\n' +
                    'Du kan ikke svare på denne meldingen.\n' +
                    'Mvh tolketjenesten i Nav';
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'noServiceAppointment';

                notificationList.add(newNotification);
                HOT_ReminderSMSService.sendSMSToInterpreterOnResourceChanged(new Set<Id>{ serviceAppointment.Id });
            }
            //inserting notifications
            try {
                HOT_NotificationCentreController.createNotification(notificationList);
            } catch (Exception e) {
                handleException(e);
            }
        }
    }

    public void screenInterpreterChanged(
        CustomNotificationType notificationType,
        Id saId,
        Set<String> recipients,
        String isScreenInterpreterString
    ) {
        ServiceAppointment serviceAppointment = this.getUpdatedSAMap().get(saId);

        if (serviceAppointment?.HOT_ServiceResource__r?.HOT_NotificationChannel__c != null) {
            //creating notification object list
            List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();
            if (
                serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_IsEmployedInterpreter__c
            ) {
                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle(
                    serviceAppointment.AppointmentNumber +
                        ' - ' +
                        serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                        ' - ' +
                        'endret til ' +
                        isScreenInterpreterString
                );
                notification.setBody(
                    'Oppdraget ' +
                        serviceAppointment.AppointmentNumber +
                        ', ' +
                        serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                        ' - ' +
                        serviceAppointment.DueDate?.format('HH:mm') +
                        ' ble endret til ' +
                        isScreenInterpreterString
                );
                notification.setNotificationTypeId(notificationType.Id);
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c =
                    serviceAppointment.AppointmentNumber +
                    ' - ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    'endret til ' +
                    isScreenInterpreterString;
                newNotification.HOT_NotificationText__c =
                    'Oppdraget ' +
                    serviceAppointment.AppointmentNumber +
                    ', ' +
                    serviceAppointment.EarliestStartTime?.format('d.M.yyyy HH:mm') +
                    ' - ' +
                    serviceAppointment.DueDate?.format('HH:mm') +
                    ' ble endret til ' +
                    isScreenInterpreterString;
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            } else {
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'SMS';
                newNotification.HOT_Subject__c =
                    'INFO\n' +
                    serviceAppointment.AppointmentNumber +
                    ' ' +
                    formatTimePeriod(serviceAppointment.EarliestStartTime, serviceAppointment.DueDate) +
                    ' er endret';
                newNotification.HOT_NotificationText__c =
                    'For mer informasjon, se tolkebestilling.nav.no.\n' +
                    'Du kan ikke svare på denne meldingen.\n' +
                    'Mvh tolketjenesten i Nav';
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);

                HOT_ReminderSMSService.sendSMSToInterpreterOnScreenInterpretation(new Set<Id>{ serviceAppointment.Id });
            }
            //inserting notifications
            try {
                HOT_NotificationCentreController.createNotification(notificationList);
            } catch (Exception e) {
                handleException(e);
            }
        }
    }
    public static String formatTimePeriod(Datetime startDate, Datetime endDate) {
        String timePeriod =
            startDate.date().format() +
            '\nKlokkeslett: ' +
            (startDate.hour() < 10 ? '0' + String.valueOf(startDate.hour()) : String.valueOf(startDate.hour())) +
            '.' +
            (startDate.minute() < 10 ? '0' + String.valueOf(startDate.minute()) : String.valueOf(startDate.minute())) +
            ' - ' +
            (endDate.hour() < 10 ? '0' + String.valueOf(endDate.hour()) : String.valueOf(endDate.hour())) +
            '.' +
            (endDate.minute() < 10 ? '0' + String.valueOf(endDate.minute()) : String.valueOf(endDate.minute()));

        return timePeriod;
    }

    public void notifyUserOnChangedResource(ServiceAppointment sa) {
        List<Id> accountIds = new List<Id>();

        ServiceAppointment updatedSA = this.getUpdatedSAMap().get(sa.Id);

        WorkOrder wo = this.getWorkOrderMap().get(updatedSA.HOT_WorkOrderLineItem__r.WorkOrderId);
        if (wo == null) {
            return;
        }
        //creating notification object list
        Set<String> recipients = new Set<String>();
        if (this.getUserIdByAccountIdMap().get(wo.HOT_Request__r.Orderer__c) != null) {
            recipients.add(this.getUserIdByAccountIdMap().get(wo.HOT_Request__r.Orderer__c));
        }
        if (recipients.size() != 0 && wo.Status == 'Dispatched') {
            if (wo.HOT_Request__r.Orderer__r.CRM_Person__r.HOT_NotificationChannel__c.contains('Push')) {
                HOT_UserNotificationService.interpreterChangeNotification(
                    getCustomNotificationType('HOT_NotifyUser'),
                    wo,
                    this.getinterpreterNamesByWorkOrderIdMap().get(wo.Id),
                    recipients
                );
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_Account__c = wo.HOT_Request__r.Orderer__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c = 'Endring av tolk';
                String text =
                    'Tolk på din bestilling er endret. \nTolk er: ' +
                    this.getinterpreterNamesByWorkOrderIdMap().get(wo.Id) +
                    '\nDato: ' +
                    wo.StartDate?.format('dd.MM.yyyy', 'Europe/Oslo') +
                    ', kl: ' +
                    wo.StartDate?.format('HH:mm', 'Europe/Oslo') +
                    ' - ' +
                    wo.EndDate?.format('HH:mm', 'Europe/Oslo') +
                    '.';
                if (text.length() > 250) {
                    newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                } else {
                    newNotification.HOT_NotificationText__c = text;
                }
                newNotification.HOT_RelatedObject__c = wo.Id;
                newNotification.HOT_RelatedObjectType__c = 'workOrder';
                try {
                    HOT_NotificationCentreController.createNotification(
                        new List<HOT_Notification__c>{ newNotification }
                    );
                } catch (Exception e) {
                    handleException(e);
                }
            } else {
                HOT_ReminderSMSService.sendSMSOnInterpreterChange(
                    new Set<Id>{ wo.Id },
                    this.getinterpreterNamesByWorkOrderIdMap().get(wo.Id)
                );
            }
        }
    }
    public void notifyInterpretersOnCoInterpreterRemoved(ServiceAppointment sa) {
        ServiceAppointment updatedSAWithInterpreterRemoved = this.getUpdatedSAMap().get(sa.Id);

        List<ServiceAppointment> relatedServiceAppointments = this.getRelatedServiceAppointments(
            updatedSAWithInterpreterRemoved
        );
        //creating notification object list
        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();
        for (ServiceAppointment serviceAppointment : relatedServiceAppointments) {
            if (
                serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c
            ) {
                Set<String> recipients = new Set<String>();
                recipients.add(serviceAppointment.HOT_ServiceResource__r.RelatedRecordId);

                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle('Medtolk tatt av oppdraget');
                notification.setBody(
                    'En medtolk er tatt av oppdraget: ' +
                        serviceAppointment.AppointmentNumber +
                        '\nDato: ' +
                        updatedSAWithInterpreterRemoved.SchedStartTime?.format('dd.MM.yyyy', 'Europe/Oslo') +
                        ', kl: ' +
                        updatedSAWithInterpreterRemoved.SchedStartTime?.format('HH:mm', 'Europe/Oslo') +
                        ' - ' +
                        updatedSAWithInterpreterRemoved.SchedEndTime?.format('HH:mm', 'Europe/Oslo') +
                        '.'
                );
                notification.setNotificationTypeId(this.getCustomNotificationTypeByName('HOT_NotifyInterpreter').Id);
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
                //creating notification object
                if (serviceAppointment.HOT_ServiceResource__c == null) {
                    return;
                }
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c = 'Medtolk tatt av oppdraget: ' + serviceAppointment.AppointmentNumber;
                String text =
                    'En medtolk er tatt av oppdraget' +
                    '.\nDato: ' +
                    updatedSAWithInterpreterRemoved.SchedStartTime?.format('dd.MM.yyyy', 'Europe/Oslo') +
                    ', kl: ' +
                    updatedSAWithInterpreterRemoved.SchedStartTime?.format('HH:mm', 'Europe/Oslo') +
                    ' - ' +
                    updatedSAWithInterpreterRemoved.SchedEndTime?.format('HH:mm', 'Europe/Oslo') +
                    '.';
                if (text.length() > 250) {
                    newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                } else {
                    newNotification.HOT_NotificationText__c = text;
                }
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';
                notificationList.add(newNotification);
            } else {
                String startEndString = HOT_ReminderSMSService.formatTimePeriod(
                    updatedSAWithInterpreterRemoved.SchedStartTime,
                    updatedSAWithInterpreterRemoved.SchedEndTime
                );
                HOT_ReminderSMSService.sendSMSOnCoInterpreterRemoved(
                    serviceAppointment.HOT_ServiceResource__r.Id,
                    startEndString,
                    serviceAppointment.AppointmentNumber
                );
                if (serviceAppointment.HOT_ServiceResource__c == null) {
                    return;
                }
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'SMS';
                newNotification.HOT_Subject__c = 'Medtolk tatt av oppdraget. ' + serviceAppointment.AppointmentNumber;
                String text = 'INFO\nEn medtolk er tatt av oppdraget\n';
                text +=
                    '.\nDato: ' +
                    HOT_ReminderSMSService.formatTimePeriod(
                        updatedSAWithInterpreterRemoved.SchedStartTime,
                        updatedSAWithInterpreterRemoved.SchedEndTime
                    );
                text += '\n\nFor mer informasjon, se tolkebestilling.nav.no. Du kan ikke svare på denne meldingen.';
                text += '\nMvh tolketjenesten i Nav';
                if (text.length() > 250) {
                    newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                } else {
                    newNotification.HOT_NotificationText__c = text;
                }
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            }
        }
        //inserting notifications
        try {
            HOT_NotificationCentreController.createNotification(notificationList);
        } catch (Exception e) {
            handleException(e);
        }
    }
    public void notifyInterpretersOnCoInterpreterAdded(ServiceAppointment sa) {
        ServiceAppointment updatedSAWithNewInterpreter = this.getUpdatedSAMap().get(sa.Id);

        List<ServiceAppointment> relatedServiceAppointments = this.getRelatedServiceAppointments(
            updatedSAWithNewInterpreter
        );

        //creating notification object list
        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();
        for (ServiceAppointment serviceAppointment : relatedServiceAppointments) {
            if (
                serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c
            ) {
                Set<String> recipients = new Set<String>();
                recipients.add(serviceAppointment.HOT_ServiceResource__r.RelatedRecordId);

                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle('Ny medtolk ' + serviceAppointment.AppointmentNumber);
                notification.setBody(
                    'Du har fått medtolk. \nTolk er: ' +
                        updatedSAWithNewInterpreter.HOT_ServiceResource__r.Name +
                        '\nDato: ' +
                        updatedSAWithNewInterpreter.SchedStartTime?.format('dd.MM.yyyy', 'Europe/Oslo') +
                        ', kl: ' +
                        updatedSAWithNewInterpreter.SchedStartTime?.format('HH:mm', 'Europe/Oslo') +
                        ' - ' +
                        updatedSAWithNewInterpreter.SchedEndTime?.format('HH:mm', 'Europe/Oslo') +
                        '.'
                );
                notification.setNotificationTypeId(this.getCustomNotificationTypeByName('HOT_NotifyInterpreter').Id);
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(notification, recipients, (SObject) serviceAppointment);
                //creating notification object
                if (serviceAppointment.HOT_ServiceResource__c == null) {
                    return;
                }
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_Serviceresource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c = 'Ny medtolk ' + serviceAppointment.AppointmentNumber;
                String text =
                    'Du har fått medtolk. \nTolk er: ' +
                    updatedSAWithNewInterpreter.HOT_ServiceResource__r.Name +
                    '.\nDato: ' +
                    updatedSAWithNewInterpreter.SchedStartTime?.format('dd.MM.yyyy', 'Europe/Oslo') +
                    ', kl: ' +
                    updatedSAWithNewInterpreter.SchedStartTime?.format('HH:mm', 'Europe/Oslo') +
                    ' - ' +
                    updatedSAWithNewInterpreter.SchedEndTime?.format('HH:mm', 'Europe/Oslo') +
                    '.';
                if (text.length() > 250) {
                    newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                } else {
                    newNotification.HOT_NotificationText__c = text;
                }
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            } else {
                String startEndString = HOT_ReminderSMSService.formatTimePeriod(
                    updatedSAWithNewInterpreter.SchedStartTime,
                    updatedSAWithNewInterpreter.SchedEndTime
                );
                HOT_ReminderSMSService.sendSMSOnNewCoInterpreterChange(
                    serviceAppointment.HOT_ServiceResource__r.Id,
                    startEndString,
                    serviceAppointment.AppointmentNumber,
                    updatedSAWithNewInterpreter.HOT_ServiceResource__r.Name
                );
                //creating notification object
                if (serviceAppointment.HOT_ServiceResource__c == null) {
                    return;
                }
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_Serviceresource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'SMS';
                newNotification.HOT_Subject__c = 'Ny medtolk ' + serviceAppointment.AppointmentNumber;
                String text = 'INFO\nDu har fått medtolk. \nTolk er:\n';
                text += updatedSAWithNewInterpreter.HOT_ServiceResource__r.Name;
                text +=
                    '.\nDato: ' +
                    HOT_ReminderSMSService.formatTimePeriod(
                        updatedSAWithNewInterpreter.SchedStartTime,
                        updatedSAWithNewInterpreter.SchedEndTime
                    );
                text += '\n\nFor mer informasjon, se tolkebestilling.nav.no. Du kan ikke svare på denne meldingen.';
                text += '\nMvh tolketjenesten i Nav';
                if (text.length() > 250) {
                    newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                } else {
                    newNotification.HOT_NotificationText__c = text;
                }
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            }
        }

        try {
            HOT_NotificationCentreController.createNotification(notificationList);
        } catch (Exception e) {
            handleException(e);
        }
    }
    public void notifyInterpretersOnChangedResource(ServiceAppointment sa) {
        ServiceAppointment updatedSAWithNewInterpreter = this.getUpdatedSAMap().get(sa.Id);

        List<ServiceAppointment> relatedServiceAppointments = this.getRelatedServiceAppointments(
            updatedSAWithNewInterpreter
        );

        // creating map for related service appointments
        Map<Id, String> schedStartEndtimeMap = new Map<Id, String>();
        Map<Id, String> appointmentNumberMap = new Map<Id, String>();
        Map<Id, String> interpreterNameMap = new Map<Id, String>();

        // Get notification type for notify interpreter
        CustomNotificationType notifyInterpreterNotificationType = this.getCustomNotificationTypeByName(
            'HOT_NotifyInterpreter'
        );

        //creating notification object list
        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();
        for (ServiceAppointment serviceAppointment : relatedServiceAppointments) {
            if (
                serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c
            ) {
                Set<String> employeeInterpreterRecipients = new Set<String>();
                employeeInterpreterRecipients.add(serviceAppointment.HOT_ServiceResource__r.RelatedRecordId);

                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle('Endring av medtolk ' + serviceAppointment.AppointmentNumber);
                notification.setBody(
                    'Medtolk på et oppdrag du er tildelt er blitt endret. \nNy tolk er: ' +
                        updatedSAWithNewInterpreter.HOT_ServiceResource__r.Name +
                        '\nDato: ' +
                        updatedSAWithNewInterpreter.SchedStartTime?.format('dd.MM.yyyy', 'Europe/Oslo') +
                        ', kl: ' +
                        updatedSAWithNewInterpreter.SchedStartTime?.format('HH:mm', 'Europe/Oslo') +
                        ' - ' +
                        updatedSAWithNewInterpreter.SchedEndTime?.format('HH:mm', 'Europe/Oslo') +
                        '.'
                );
                notification.setNotificationTypeId(notifyInterpreterNotificationType.Id);
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(
                    notification,
                    employeeInterpreterRecipients,
                    (SObject) serviceAppointment
                );
                //creating notification object
                if (serviceAppointment.HOT_ServiceResource__c == null) {
                    return;
                }
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c = 'Endring av medtolk ' + serviceAppointment.AppointmentNumber;
                String text =
                    'Medtolk på et oppdrag du er tildelt er blitt endret.  \nNy tolk er: ' +
                    updatedSAWithNewInterpreter.HOT_ServiceResource__r.Name +
                    '.\nDato: ' +
                    updatedSAWithNewInterpreter.SchedStartTime?.format('dd.MM.yyyy', 'Europe/Oslo') +
                    ', kl: ' +
                    updatedSAWithNewInterpreter.SchedStartTime?.format('HH:mm', 'Europe/Oslo') +
                    ' - ' +
                    updatedSAWithNewInterpreter.SchedEndTime?.format('HH:mm', 'Europe/Oslo') +
                    '.';
                if (text.length() > 250) {
                    newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                } else {
                    newNotification.HOT_NotificationText__c = text;
                }
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            } else {
                String startEndString = HOT_ReminderSMSService.formatTimePeriod(
                    updatedSAWithNewInterpreter.SchedStartTime,
                    updatedSAWithNewInterpreter.SchedEndTime
                );

                Id srId = serviceAppointment.HOT_ServiceResource__c;

                schedStartEndtimeMap.put(srId, startEndString);
                appointmentNumberMap.put(srId, serviceAppointment.AppointmentNumber);
                interpreterNameMap.put(srId, updatedSAWithNewInterpreter.HOT_ServiceResource__r.Name);

                if (serviceAppointment.HOT_ServiceResource__c == null) {
                    continue;
                }
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                if (serviceAppointment.HOT_ServiceResource__r.AccountId != null) {
                    newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                    newNotification.HOT_NotificationChannel__c = 'SMS';
                    newNotification.HOT_Subject__c = 'Endring av medtolk ' + serviceAppointment.AppointmentNumber;
                    String text = 'INFO\nMedtolk på et oppdrag du er tildelt er blitt endret. \nNy tolk er:\n';
                    text += updatedSAWithNewInterpreter.HOT_ServiceResource__r.Name;
                    text +=
                        '.\nDato: ' +
                        HOT_ReminderSMSService.formatTimePeriod(
                            updatedSAWithNewInterpreter.SchedStartTime,
                            updatedSAWithNewInterpreter.SchedEndTime
                        );
                    text += '\n\nFor mer informasjon, se tolkebestilling.nav.no. Du kan ikke svare på denne meldingen.';
                    text += '\nMvh tolketjenesten i Nav';
                    if (text.length() > 250) {
                        newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                    } else {
                        newNotification.HOT_NotificationText__c = text;
                    }
                    newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                    newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                    notificationList.add(newNotification);
                }
            }
        }

        if (!schedStartEndtimeMap.isEmpty()) {
            HOT_ReminderSMSService.sendSMSOnCoInterpreterChange(
                schedStartEndtimeMap,
                appointmentNumberMap,
                interpreterNameMap
            );
        }
        //inserting notifications
        try {
            HOT_NotificationCentreController.createNotification(notificationList);
        } catch (Exception e) {
            handleException(e);
        }
    }

    @Future
    public static void notifyInterpretersOnNewFiles(Set<Id> saIds) {
        List<ServiceAppointment> saList = [
            SELECT
                AppointmentNumber,
                HOT_ServiceResource__c,
                HOT_AssignedResourceId__c,
                HOT_IsEmployedInterpreter__c,
                HOT_ServiceResource__r.AccountId,
                HOT_ServiceResource__r.RelatedRecordId,
                HOT_ServiceResource__r.HOT_MobilePhone__c,
                HOT_ServiceResource__r.HOT_NotificationChannel__c,
                HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c
            FROM ServiceAppointment
            WHERE Id IN :saIds
        ];
        //creating notification object list
        List<HOT_Notification__c> notificationList = new List<HOT_Notification__c>();
        for (ServiceAppointment serviceAppointment : saList) {
            if (
                serviceAppointment.HOT_ServiceResource__c != null &&
                (serviceAppointment.HOT_ServiceResource__r.HOT_NotificationChannel__c.contains('Push') ||
                serviceAppointment.HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c)
            ) {
                Set<String> employeeInterpreterRecipients = new Set<String>();
                employeeInterpreterRecipients.add(serviceAppointment.HOT_ServiceResource__r.RelatedRecordId);

                Messaging.CustomNotification notification = new Messaging.CustomNotification();
                notification.setTitle('Nytt vedlegg er lagt til ' + serviceAppointment.AppointmentNumber);
                notification.setBody('Det er blitt lagt til et vedlegg på ' + serviceAppointment.AppointmentNumber);
                notification.setNotificationTypeId(getCustomNotificationType('HOT_NotifyInterpreter').Id);
                if (!serviceAppointment.HOT_IsEmployedInterpreter__c) {
                    String targetPageRef = getTargetPageRefInterpreter('my', serviceAppointment.Id);
                    notification.setTargetPageRef(targetPageRef);
                }
                notification.setTargetId(serviceAppointment.Id);

                HOT_NotificationHandler.sendNotification(
                    notification,
                    employeeInterpreterRecipients,
                    (SObject) serviceAppointment
                );
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                newNotification.HOT_NotificationChannel__c = 'Push-varsel i appen';
                newNotification.HOT_Subject__c = 'Nytt vedlegg er lagt til ' + serviceAppointment.AppointmentNumber;
                String text = 'Det er blitt lagt til et vedlegg på ' + serviceAppointment.AppointmentNumber;
                if (text.length() > 250) {
                    newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                } else {
                    newNotification.HOT_NotificationText__c = text;
                }
                newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                notificationList.add(newNotification);
            } else {
                HOT_ReminderSMSService.sendSMSOnNewFilesAdded(new List<ServiceAppointment>{ serviceAppointment });
                if (serviceAppointment.HOT_ServiceResource__c == null) {
                    return;
                }
                //creating notification object
                HOT_Notification__c newNotification = new HOT_Notification__c();
                if (serviceAppointment.HOT_ServiceResource__r.AccountId != null) {
                    newNotification.HOT_ServiceResource__c = serviceAppointment.HOT_ServiceResource__c;
                    newNotification.HOT_NotificationChannel__c = 'SMS';
                    newNotification.HOT_Subject__c = 'Nytt vedlegg er lagt til ' + serviceAppointment.AppointmentNumber;
                    String text = 'Det er blitt lagt til et vedlegg på ' + serviceAppointment.AppointmentNumber;
                    text += '\n\nFor mer informasjon, se tolkebestilling.nav.no. Du kan ikke svare på denne meldingen.';
                    text += '\nMvh tolketjenesten i Nav';
                    if (text.length() > 250) {
                        newNotification.HOT_NotificationText__c = text.substring(0, 250) + ' ...';
                    } else {
                        newNotification.HOT_NotificationText__c = text;
                    }
                    newNotification.HOT_RelatedObject__c = serviceAppointment.Id;
                    newNotification.HOT_RelatedObjectType__c = 'serviceAppointment';

                    notificationList.add(newNotification);
                }
            }
        }
        //inserting notifications
        try {
            HOT_NotificationCentreController.createNotification(notificationList);
        } catch (Exception e) {
            handleException(e);
        }
    }

    public static CustomNotificationType getCustomNotificationType(String devName) {
        CustomNotificationType notificationType = [
            SELECT Id, DeveloperName
            FROM CustomNotificationType
            WHERE DeveloperName = :devName
        ];
        return notificationType;
    }

    public static String getTargetPageRefInterpreter(String targetList, Id targetId) {
        String pageRef =
            '{type: "comm__namedPage",attributes: {pageName: "mine-oppdrag"}, state: {from: "mine-varsler", list: "' +
            targetList +
            '", id: "' +
            targetId +
            '"}}';
        return pageRef;
    }
    public static String getTargetPageRefInterpreterOnChanged(String targetList, Id targetId) {
        String pageRef =
            '{type: "comm__namedPage",attributes: {pageName: "mine-oppdrag"}, state: {list: "' +
            targetList +
            '", id: "' +
            targetId +
            '"}}';
        return pageRef;
    }

    private static Map<String, CustomNotificationType> getCustomNotificationTypeByNameMap() {
        Map<String, CustomNotificationType> cntMap = new Map<String, CustomNotificationType>();
        List<CustomNotificationType> cntList = [SELECT Id, DeveloperName FROM CustomNotificationType];
        for (CustomNotificationType cnt : cntList) {
            cntMap.put(cnt.DeveloperName, cnt);
        }
        return cntMap;
    }

    public CustomNotificationType getCustomNotificationTypeByName(String Name) {
        if (this.customNotificationTypeByName == null) {
            this.customNotificationTypeByName = HOT_ServiceAppointmentNotification.getCustomNotificationTypeByNameMap();
        }
        return this.customNotificationTypeByName.get(Name);
    }
    private static Map<Id, ServiceAppointment> getUpdatedServiceAppointments(
        List<ServiceAppointment> serviceAppointments
    ) {
        Map<Id, ServiceAppointment> saMap = new Map<Id, ServiceAppointment>(
            [
                SELECT
                    Id,
                    DueDate,
                    AccountId,
                    SchedEndTime,
                    SchedStartTime,
                    AppointmentNumber,
                    EarliestStartTime,
                    HOT_AddressFormated__c,
                    HOT_Request__r.Orderer__c,
                    HOT_AssignedResourceId__c,
                    HOT_ServiceResource__r.Name,
                    HOT_IsEmployedInterpreter__c,
                    HOT_ServiceResource__r.AccountId,
                    HOT_WorkOrderLineItem__r.WorkOrderId,
                    HOT_ServiceResource__r.HOT_NotificationChannel__c,
                    HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c
                FROM ServiceAppointment
                WHERE Id IN :serviceAppointments
            ]
        );
        return saMap;
    }
    private Map<Id, ServiceAppointment> getUpdatedSAMap() {
        if (this.updatedSAMap == null) {
            this.updatedSAMap = HOT_ServiceAppointmentNotification.getUpdatedServiceAppointments(this.originalSaList);
        }
        return this.updatedSAMap;
    }
    private static List<User> getUserByAccountIds(Set<Id> accountIds) {
        List<User> users = [SELECT Id, AccountId FROM User WHERE AccountId IN :accountIds];
        return users;
    }
    //denne brukes til å sende varsel til bruker.
    private Map<Id, Id> getUserIdByAccountIdMap() {
        if (this.userIdByAccountIdMap == null) {
            Set<Id> accountIds = new Set<Id>();
            for (ServiceAppointment sa : this.getUpdatedSAMap().values()) {
                accountIds.add(sa.HOT_Request__r.Orderer__c);
            }
            Map<Id, Id> userByAccountMap = new Map<Id, Id>();
            for (User u : HOT_ServiceAppointmentNotification.getUserByAccountIds(accountIds)) {
                userByAccountMap.put(u.AccountId, u.Id);
            }
            this.userIdByAccountIdMap = userByAccountMap;
        }
        return this.userIdByAccountIdMap;
    }
    private static List<User> getUsersByUserIds(Set<Id> userIds) {
        List<User> users = [SELECT Id, AccountId FROM User WHERE Id IN :userIds];
        return users;
    }

    private static List<ServiceAppointment> getRelatedServiceAppointments(Set<Id> workOrderIds) {
        return [
            SELECT
                Id,
                SchedEndTime,
                SchedStartTime,
                AppointmentNumber,
                HOT_ServiceResource__r.Id,
                HOT_ServiceResource__r.AccountId,
                HOT_WorkOrderLineItem__r.WorkOrderId,
                HOT_ServiceResource__r.RelatedRecordId,
                HOT_ServiceResource__r.HOT_NotificationChannel__c,
                HOT_ServiceResource__r.HOT_IsEmployedInterpreter__c,
                HOT_ServiceResource__r.HOT_IsFreelanceInterpreter__c
            FROM ServiceAppointment
            WHERE
                HOT_WorkOrderLineItem__r.WorkOrderId IN :workOrderIds
                AND Status = 'Dispatched'
                AND HOT_IsImageInterpreter__c = FALSE
        ];
    }
    private Map<Id, Map<Id, ServiceAppointment>> getServiceAppointmentByWorkOrderIdMap() {
        if (this.serviceAppointmentByWorkOrderIdMap == null) {
            Set<Id> workOrderIds = new Set<Id>();
            for (ServiceAppointment sa : this.getUpdatedSAMap().values()) {
                if (sa.HOT_WorkOrderLineItem__r.WorkOrderId != null) {
                    workOrderIds.add(sa.HOT_WorkOrderLineItem__r.WorkOrderId);
                }
            }
            this.serviceAppointmentByWorkOrderIdMap = new Map<Id, Map<Id, ServiceAppointment>>();
            for (
                ServiceAppointment sa : HOT_ServiceAppointmentNotification.getRelatedServiceAppointments(workOrderIds)
            ) {
                if (this.serviceAppointmentByWorkOrderIdMap.containsKey(sa.HOT_WorkOrderLineItem__r.WorkOrderId)) {
                    this.serviceAppointmentByWorkOrderIdMap.get(sa.HOT_WorkOrderLineItem__r.WorkOrderId).put(sa.Id, sa);
                } else {
                    this.serviceAppointmentByWorkOrderIdMap.put(
                        sa.HOT_WorkOrderLineItem__r.WorkOrderId,
                        new Map<Id, ServiceAppointment>{ sa.Id => sa }
                    );
                }
            }
        }
        return this.serviceAppointmentByWorkOrderIdMap;
    }
    private List<ServiceAppointment> getRelatedServiceAppointments(ServiceAppointment sa) {
        if (
            sa.HOT_WorkOrderLineItem__r?.WorkOrderId == null ||
            !this.getServiceAppointmentByWorkOrderIdMap().containsKey(sa.HOT_WorkOrderLineItem__r.WorkOrderId)
        ) {
            return new List<ServiceAppointment>();
        }
        Map<Id, ServiceAppointment> relatedServiceAppointmentMap = new Map<Id, ServiceAppointment>();
        relatedServiceAppointmentMap.putAll(
            this.getServiceAppointmentByWorkOrderIdMap().get(sa.HOT_WorkOrderLineItem__r.WorkOrderId)
        );
        relatedServiceAppointmentMap.remove(sa.Id);
        return relatedServiceAppointmentMap.values();
    }
    private static List<WorkOrder> getWorkOrders(Set<Id> workOrderIds) {
        List<WorkOrder> workordersList = [
            SELECT
                Id,
                Status,
                EndDate,
                StartDate,
                AccountId,
                HOT_Interpreters__c,
                HOT_Request__r.Orderer__c,
                HOT_Request__r.IsNotNotifyAccount__c,
                HOT_Request__r.Orderer__r.CRM_Person__r.HOT_NotificationChannel__c,
                HOT_Request__r.Orderer__r.CRM_Person__r.HOT_IsReservationAgainstNotifications__c
            FROM WorkOrder
            WHERE
                Id IN :workOrderIds
                AND HOT_Request__r.Orderer__c != NULL
                AND HOT_Request__r.IsOrdererWantStatusUpdateOnSMS__c = TRUE
                AND HOT_Request__r.Orderer__r.CRM_Person__r.HOT_IsReservationAgainstNotifications__c = FALSE
        ];
        return workordersList;
    }
    private Map<Id, WorkOrder> getWorkOrderMap() {
        if (this.workOrderMap == null) {
            Set<Id> workOrderIds = new Set<Id>();
            for (ServiceAppointment sa : this.getUpdatedSaMap().values()) {
                workOrderIds.add(sa.HOT_WorkOrderLineItem__r.WorkOrderId);
            }
            this.workOrderMap = new Map<Id, WorkOrder>(HOT_ServiceAppointmentNotification.getWorkOrders(workOrderIds));
        }
        return this.workOrderMap;
    }
    private Map<Id, String> getinterpreterNamesByWorkOrderIdMap() {
        if (this.interpreterNamesByWorkOrderIdMap == null) {
            this.interpreterNamesByWorkOrderIdMap = HOT_ReminderSMSService.interpreterNamesByWorkOrderIds(
                this.getWorkOrderMap().values()
            );
        }
        return this.interpreterNamesByWorkOrderIdMap;
    }
    private static List<ServiceResource> getServiceResourceList(Set<Id> srIds) {
        List<ServiceResource> serviceResourceList = [
            SELECT Id, HOT_NotificationChannel__c, AccountId
            FROM ServiceResource
            WHERE Id IN :srIds AND HOT_NotificationChannel__c != NULL
        ];
        return serviceResourceList;
    }
    private Map<Id, ServiceResource> getServiceResourceMap() {
        if (this.serviceResourceMap == null) {
            Set<Id> srIds = new Set<Id>();
            for (ServiceAppointment sa : this.oldSAMap.values()) {
                if (sa.HOT_ServiceResource__c != null) {
                    srIds.add(sa.HOT_ServiceResource__c);
                }
            }
            this.serviceResourceMap = new Map<Id, ServiceResource>(
                HOT_ServiceAppointmentNotification.getServiceResourceList(srIds)
            );
        }
        return this.serviceResourceMap;
    }
    public HOT_ServiceAppointmentNotification(List<ServiceAppointment> saList, Map<Id, ServiceAppointment> oldSaMap) {
        this.originalSaList = saList;
        this.oldSAMap = oldSaMap;
    }
}
