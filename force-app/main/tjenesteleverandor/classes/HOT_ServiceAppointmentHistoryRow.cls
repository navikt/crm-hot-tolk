public class HOT_ServiceAppointmentHistoryRow {
    @AuraEnabled
    public Id id { get; set; }
    @AuraEnabled
    public Datetime createdDate { get; set; }
    @AuraEnabled
    public String fieldLabel { get; set; }
    @AuraEnabled
    public Object oldValue { get; set; }
    @AuraEnabled
    public Object newValue { get; set; }

    public HOT_ServiceAppointmentHistoryRow(ServiceAppointmentHistory entry, String fieldLabel) {
        this.id = entry.Id;
        this.createdDate = entry.CreatedDate;
        this.fieldLabel = fieldLabel;
        this.oldValue = entry.OldValue;
        this.newValue = entry.NewValue;
    }
}
