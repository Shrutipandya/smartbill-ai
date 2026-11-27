trigger PaymentTrigger on Payment__c (before insert, before update, after insert, after update, after delete, after undelete) {
    if (Trigger.isBefore) {
        PaymentTriggerHandler.validateNoOverpayment(Trigger.new);
    } else if (Trigger.isDelete) {
        PaymentTriggerHandler.refreshInvoiceStatuses(Trigger.old, null);
    } else {
        PaymentTriggerHandler.refreshInvoiceStatuses(Trigger.new, Trigger.oldMap);
    }
}
