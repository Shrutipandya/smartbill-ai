/**
 * Keeps payments and invoice status consistent.
 *  - Blocks Successful payments that would push collected funds above the invoice amount.
 *  - Maintains Paid / Partially Paid status from Successful payment totals.
 * Runs without sharing on purpose: consistency rules must apply regardless of who records the payment.
 * It never exposes data; it only validates and updates status.
 */
public without sharing class PaymentTriggerHandler {

    private static Boolean isSuccessful(Payment__c p) {
        return p.Payment_Status__c == InvoiceCalculationService.PAYMENT_SUCCESSFUL;
    }

    public static void validateNoOverpayment(List<Payment__c> newRecords) {
        Set<Id> invoiceIds = new Set<Id>();
        Set<Id> excludeIds = new Set<Id>();
        for (Payment__c p : newRecords) {
            if (p.Id != null) {
                excludeIds.add(p.Id);
            }
            if (isSuccessful(p) && p.Invoice__c != null) {
                invoiceIds.add(p.Invoice__c);
            }
        }
        if (invoiceIds.isEmpty()) {
            return;
        }
        Map<Id, Decimal> running = new Map<Id, Decimal>();
        for (AggregateResult ar : [
            SELECT Invoice__c inv, SUM(Payment_Amount__c) total
            FROM Payment__c
            WHERE Invoice__c IN :invoiceIds AND Payment_Status__c = 'Successful' AND Id NOT IN :excludeIds
            GROUP BY Invoice__c
        ]) {
            running.put((Id) ar.get('inv'), (Decimal) ar.get('total'));
        }
        Map<Id, Invoice__c> invoices = new Map<Id, Invoice__c>([
            SELECT Id, Invoice_Amount__c FROM Invoice__c WHERE Id IN :invoiceIds
        ]);
        for (Payment__c p : newRecords) {
            if (!isSuccessful(p) || p.Invoice__c == null || p.Payment_Amount__c == null) {
                continue;
            }
            Invoice__c inv = invoices.get(p.Invoice__c);
            if (inv == null || inv.Invoice_Amount__c == null) {
                continue;
            }
            Decimal current = running.containsKey(p.Invoice__c) ? running.get(p.Invoice__c) : 0;
            Decimal total = current + p.Payment_Amount__c;
            if (total > inv.Invoice_Amount__c) {
                p.addError('Successful payments cannot exceed the invoice amount.');
            } else {
                running.put(p.Invoice__c, total);
            }
        }
    }

    public static void refreshInvoiceStatuses(List<Payment__c> records, Map<Id, Payment__c> oldMap) {
        Set<Id> invoiceIds = new Set<Id>();
        for (Payment__c p : records) {
            if (p.Invoice__c != null) {
                invoiceIds.add(p.Invoice__c);
            }
        }
        if (oldMap != null) {
            for (Payment__c p : oldMap.values()) {
                if (p.Invoice__c != null) {
                    invoiceIds.add(p.Invoice__c);
                }
            }
        }
        if (invoiceIds.isEmpty()) {
            return;
        }
        Map<Id, Decimal> collected = InvoiceCalculationService.collectedByInvoice(invoiceIds, AccessLevel.SYSTEM_MODE);
        List<Invoice__c> toUpdate = new List<Invoice__c>();
        for (Invoice__c inv : [
            SELECT Id, Invoice_Amount__c, Invoice_Status__c FROM Invoice__c WHERE Id IN :invoiceIds
        ]) {
            String current = inv.Invoice_Status__c;
            if (current == 'Cancelled' || current == 'Draft') {
                continue;
            }
            Decimal paid = collected.containsKey(inv.Id) ? collected.get(inv.Id) : 0;
            String target = current;
            if (inv.Invoice_Amount__c != null && inv.Invoice_Amount__c > 0 && paid >= inv.Invoice_Amount__c) {
                target = 'Paid';
            } else if (paid > 0) {
                target = 'Partially Paid';
            } else if (current == 'Paid' || current == 'Partially Paid') {
                target = 'Sent';
            }
            if (target != current) {
                inv.Invoice_Status__c = target;
                toUpdate.add(inv);
            }
        }
        if (!toUpdate.isEmpty()) {
            update toUpdate;
        }
    }
}
