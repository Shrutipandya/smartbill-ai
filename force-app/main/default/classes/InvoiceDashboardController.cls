/**
 * Read-only data provider for the invoiceDashboard LWC. Covers up to the 500 most recently invoiced
 * records the user can access; the table shows the first 100.
 */
public with sharing class InvoiceDashboardController {

    private static final Integer INVOICE_QUERY_LIMIT = 500;
    private static final Integer TABLE_ROW_LIMIT = 100;
    private static final Integer RECENT_PAYMENT_LIMIT = 10;

    public class Kpis {
        @AuraEnabled public Integer invoiceCount;
        @AuraEnabled public Decimal totalInvoiced;
        @AuraEnabled public Decimal totalCollected;
        @AuraEnabled public Decimal totalOutstanding;
        @AuraEnabled public Integer overdueCount;
    }

    public class InvoiceRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String invoiceNumber;
        @AuraEnabled public String customerName;
        @AuraEnabled public Decimal invoiceAmount;
        @AuraEnabled public Decimal collectedAmount;
        @AuraEnabled public Decimal outstandingAmount;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public String status;
        @AuraEnabled public String displayStatus;
        @AuraEnabled public Boolean isOverdue;
    }

    public class PaymentRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String paymentNumber;
        @AuraEnabled public String invoiceNumber;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public Date paymentDate;
        @AuraEnabled public String method;
    }

    public class DashboardData {
        @AuraEnabled public Kpis kpis;
        @AuraEnabled public List<InvoiceRow> invoices = new List<InvoiceRow>();
        @AuraEnabled public List<PaymentRow> recentPayments = new List<PaymentRow>();
        @AuraEnabled public Boolean truncated = false;
        @AuraEnabled public String currencyCode;
    }

    @AuraEnabled(cacheable=true)
    public static DashboardData getDashboardData() {
        try {
            List<Invoice__c> invoices = [
                SELECT Id, Name, Account__c, Account__r.Name, Invoice_Amount__c, Invoice_Date__c,
                       Due_Date__c, Invoice_Status__c, Description__c
                FROM Invoice__c
                WITH USER_MODE
                ORDER BY Due_Date__c ASC, Name ASC
                LIMIT :INVOICE_QUERY_LIMIT
            ];
            List<InvoiceCalculationService.InvoiceSnapshot> snapshots = InvoiceCalculationService.buildSnapshots(invoices);
            InvoiceCalculationService.Totals t = InvoiceCalculationService.summarize(snapshots);

            DashboardData data = new DashboardData();
            data.currencyCode = UserInfo.getDefaultCurrency();
            data.truncated = invoices.size() >= INVOICE_QUERY_LIMIT;
            data.kpis = new Kpis();
            data.kpis.invoiceCount = t.invoiceCount;
            data.kpis.totalInvoiced = t.totalInvoiced;
            data.kpis.totalCollected = t.totalCollected;
            data.kpis.totalOutstanding = t.totalOutstanding;
            data.kpis.overdueCount = t.overdueCount;

            for (InvoiceCalculationService.InvoiceSnapshot s : snapshots) {
                if (data.invoices.size() >= TABLE_ROW_LIMIT) {
                    break;
                }
                InvoiceRow row = new InvoiceRow();
                row.id = s.invoiceId;
                row.invoiceNumber = s.invoiceNumber;
                row.customerName = s.accountName;
                row.invoiceAmount = s.invoiceAmount;
                row.collectedAmount = s.collectedAmount;
                row.outstandingAmount = s.outstandingAmount;
                row.dueDate = s.dueDate;
                row.status = s.status;
                row.isOverdue = s.isOverdue;
                row.displayStatus = s.isOverdue ? 'Overdue' : s.status;
                data.invoices.add(row);
            }

            for (Payment__c p : [
                SELECT Id, Name, Invoice__r.Name, Payment_Amount__c, Payment_Date__c, Payment_Method__c
                FROM Payment__c
                WHERE Payment_Status__c = 'Successful'
                WITH USER_MODE
                ORDER BY Payment_Date__c DESC NULLS LAST, CreatedDate DESC
                LIMIT :RECENT_PAYMENT_LIMIT
            ]) {
                PaymentRow row = new PaymentRow();
                row.id = p.Id;
                row.paymentNumber = p.Name;
                row.invoiceNumber = p.Invoice__r != null ? p.Invoice__r.Name : null;
                row.amount = InvoiceCalculationService.money(p.Payment_Amount__c);
                row.paymentDate = p.Payment_Date__c;
                row.method = p.Payment_Method__c;
                data.recentPayments.add(row);
            }
            return data;
        } catch (Exception e) {
            String msg = SmartBillUtil.safeMessage(e);
            AuraHandledException ex = new AuraHandledException(msg);
            ex.setMessage(msg);
            throw ex;
        }
    }
}
