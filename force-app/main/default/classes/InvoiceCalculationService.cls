/**
 * Single source of truth for financial calculations.
 *   Outstanding = Invoice Amount - SUM(Successful payments)
 *   Overdue     = not Cancelled/Paid AND Due Date < today AND Outstanding > 0
 * Language models never calculate totals; they only describe the values produced here.
 */
public with sharing class InvoiceCalculationService {

    public static final String STATUS_PAID = 'Paid';
    public static final String STATUS_CANCELLED = 'Cancelled';
    public static final String PAYMENT_SUCCESSFUL = 'Successful';

    public class InvoiceSnapshot {
        public Id invoiceId;
        public String invoiceNumber;
        public Id accountId;
        public String accountName;
        public Decimal invoiceAmount;
        public Decimal collectedAmount;
        public Decimal outstandingAmount;
        public Date invoiceDate;
        public Date dueDate;
        public String status;
        public String description;
        public Boolean isOverdue;
        public Integer daysOverdue;
        public Boolean isOverpaid;
    }

    public class Totals {
        public Integer invoiceCount = 0;
        public Integer paidCount = 0;
        public Integer overdueCount = 0;
        public Decimal totalInvoiced = 0;
        public Decimal totalCollected = 0;
        public Decimal totalOutstanding = 0;
        public Decimal totalOverdueOutstanding = 0;
    }

    public static Decimal money(Decimal value) {
        return value == null ? 0 : value.setScale(2, RoundingMode.HALF_UP);
    }

    /** Cancelled invoices carry no balance. Overpayments never produce a negative balance. */
    public static Decimal calculateOutstanding(String status, Decimal invoiceAmount, Decimal collected) {
        if (status == STATUS_CANCELLED) {
            return 0;
        }
        Decimal result = money(invoiceAmount) - money(collected);
        return result < 0 ? 0 : result;
    }

    public static Boolean isOverdue(String status, Date dueDate, Decimal outstanding, Date asOf) {
        if (status == STATUS_CANCELLED || status == STATUS_PAID) {
            return false;
        }
        return dueDate != null && asOf != null && dueDate < asOf && outstanding != null && outstanding > 0;
    }

    public static Map<Id, Decimal> collectedByInvoice(Set<Id> invoiceIds) {
        return collectedByInvoice(invoiceIds, AccessLevel.USER_MODE);
    }

    /** One aggregate query for any number of invoices. Only Successful payments are counted. */
    public static Map<Id, Decimal> collectedByInvoice(Set<Id> invoiceIds, AccessLevel accessLevel) {
        Map<Id, Decimal> result = new Map<Id, Decimal>();
        if (invoiceIds == null || invoiceIds.isEmpty()) {
            return result;
        }
        String soql = 'SELECT Invoice__c inv, SUM(Payment_Amount__c) total FROM Payment__c '
            + 'WHERE Invoice__c IN :invoiceIds AND Payment_Status__c = :successful GROUP BY Invoice__c';
        Map<String, Object> binds = new Map<String, Object>{
            'invoiceIds' => invoiceIds,
            'successful' => PAYMENT_SUCCESSFUL
        };
        for (SObject row : Database.queryWithBinds(soql, binds, accessLevel)) {
            AggregateResult ar = (AggregateResult) row;
            result.put((Id) ar.get('inv'), (Decimal) ar.get('total'));
        }
        return result;
    }

    public static List<InvoiceSnapshot> buildSnapshots(List<Invoice__c> invoices) {
        Set<Id> ids = new Set<Id>();
        for (Invoice__c inv : invoices) {
            ids.add(inv.Id);
        }
        return buildSnapshots(invoices, collectedByInvoice(ids));
    }

    public static List<InvoiceSnapshot> buildSnapshots(List<Invoice__c> invoices, Map<Id, Decimal> collectedMap) {
        List<InvoiceSnapshot> snapshots = new List<InvoiceSnapshot>();
        Date today = Date.today();
        for (Invoice__c inv : invoices) {
            InvoiceSnapshot s = new InvoiceSnapshot();
            s.invoiceId = inv.Id;
            s.invoiceNumber = inv.Name;
            s.accountId = inv.Account__c;
            s.accountName = inv.Account__r != null ? inv.Account__r.Name : null;
            s.invoiceAmount = money(inv.Invoice_Amount__c);
            s.collectedAmount = money(collectedMap.get(inv.Id));
            s.outstandingAmount = calculateOutstanding(inv.Invoice_Status__c, inv.Invoice_Amount__c, s.collectedAmount);
            s.invoiceDate = inv.Invoice_Date__c;
            s.dueDate = inv.Due_Date__c;
            s.status = inv.Invoice_Status__c;
            s.description = inv.Description__c;
            s.isOverdue = isOverdue(inv.Invoice_Status__c, inv.Due_Date__c, s.outstandingAmount, today);
            s.daysOverdue = s.isOverdue ? inv.Due_Date__c.daysBetween(today) : 0;
            s.isOverpaid = inv.Invoice_Status__c != STATUS_CANCELLED && s.collectedAmount > s.invoiceAmount;
            snapshots.add(s);
        }
        return snapshots;
    }

    /** Aggregates snapshots. Cancelled invoices are excluded from every total. */
    public static Totals summarize(List<InvoiceSnapshot> snapshots) {
        Totals t = new Totals();
        for (InvoiceSnapshot s : snapshots) {
            if (s.status == STATUS_CANCELLED) {
                continue;
            }
            t.invoiceCount++;
            t.totalInvoiced += s.invoiceAmount;
            t.totalCollected += s.collectedAmount;
            t.totalOutstanding += s.outstandingAmount;
            if (s.outstandingAmount == 0) {
                t.paidCount++;
            }
            if (s.isOverdue) {
                t.overdueCount++;
                t.totalOverdueOutstanding += s.outstandingAmount;
            }
        }
        return t;
    }
}
