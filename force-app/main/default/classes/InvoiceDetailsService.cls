/**
 * Retrieves invoices and their payment history in two queries regardless of how many invoices are requested.
 */
public with sharing class InvoiceDetailsService {

    public class PaymentInfo {
        public String paymentNumber;
        public Decimal amount;
        public Date paymentDate;
        public String method;
        public String status;
        public String transactionReference;
    }

    public class InvoiceDetails {
        public InvoiceCalculationService.InvoiceSnapshot invoice;
        public List<PaymentInfo> payments = new List<PaymentInfo>();
    }

    /** Returns details keyed by upper-case invoice number. Missing or inaccessible invoices are simply absent. */
    public static Map<String, InvoiceDetails> getByInvoiceNumbers(Set<String> invoiceNumbers) {
        Map<String, InvoiceDetails> result = new Map<String, InvoiceDetails>();
        if (invoiceNumbers == null || invoiceNumbers.isEmpty()) {
            return result;
        }
        List<Invoice__c> invoices = [
            SELECT Id, Name, Account__c, Account__r.Name, Invoice_Amount__c, Invoice_Date__c,
                   Due_Date__c, Invoice_Status__c, Description__c
            FROM Invoice__c
            WHERE Name IN :invoiceNumbers
            WITH USER_MODE
            LIMIT 200
        ];
        if (invoices.isEmpty()) {
            return result;
        }
        Set<Id> ids = new Map<Id, Invoice__c>(invoices).keySet();
        List<InvoiceCalculationService.InvoiceSnapshot> snapshots = InvoiceCalculationService.buildSnapshots(invoices);

        Map<Id, InvoiceDetails> byId = new Map<Id, InvoiceDetails>();
        for (InvoiceCalculationService.InvoiceSnapshot s : snapshots) {
            InvoiceDetails d = new InvoiceDetails();
            d.invoice = s;
            byId.put(s.invoiceId, d);
            result.put(s.invoiceNumber.toUpperCase(), d);
        }
        for (Payment__c p : [
            SELECT Id, Name, Invoice__c, Payment_Amount__c, Payment_Date__c, Payment_Method__c,
                   Payment_Status__c, Transaction_Reference__c
            FROM Payment__c
            WHERE Invoice__c IN :ids
            WITH USER_MODE
            ORDER BY Payment_Date__c DESC NULLS LAST, CreatedDate DESC
            LIMIT 2000
        ]) {
            PaymentInfo info = new PaymentInfo();
            info.paymentNumber = p.Name;
            info.amount = InvoiceCalculationService.money(p.Payment_Amount__c);
            info.paymentDate = p.Payment_Date__c;
            info.method = p.Payment_Method__c;
            info.status = p.Payment_Status__c;
            info.transactionReference = p.Transaction_Reference__c;
            byId.get(p.Invoice__c).payments.add(info);
        }
        return result;
    }
}
