/**
 * Builds safe, bounded invoice searches. All user input is passed as bind variables
 * (never concatenated) and queries run in USER_MODE so CRUD/FLS/sharing apply.
 */
public with sharing class InvoiceSearchService {

    public static final Integer DEFAULT_LIMIT = 25;
    public static final Integer MAX_LIMIT = 100;

    public class Criteria {
        public String invoiceNumber;
        public String customerName;
        public String status;
        public Boolean overdueOnly = false;
        public Date dueDateFrom;
        public Date dueDateTo;
        public Date invoiceDateFrom;
        public Date invoiceDateTo;
        public Integer maxResults;
    }

    public class SearchResult {
        public List<InvoiceCalculationService.InvoiceSnapshot> invoices = new List<InvoiceCalculationService.InvoiceSnapshot>();
        public Boolean truncated = false;
    }

    public static SearchResult search(Criteria criteria) {
        Criteria c = criteria == null ? new Criteria() : criteria;
        Integer rowLimit = (c.maxResults == null || c.maxResults < 1) ? DEFAULT_LIMIT : Math.min(c.maxResults, MAX_LIMIT);
        Boolean overdueOnly = c.overdueOnly == true;

        List<String> clauses = new List<String>();
        Map<String, Object> binds = new Map<String, Object>();

        String num = SmartBillUtil.normalizeInvoiceNumber(c.invoiceNumber);
        if (num != null) {
            clauses.add('Name LIKE :invoiceNumber');
            binds.put('invoiceNumber', '%' + SmartBillUtil.escapeLike(num) + '%');
        }
        if (!String.isBlank(c.customerName)) {
            clauses.add('Account__r.Name LIKE :customerName');
            binds.put('customerName', '%' + SmartBillUtil.escapeLike(c.customerName.trim()) + '%');
        }
        if (!String.isBlank(c.status)) {
            if (c.status.trim().equalsIgnoreCase('Overdue')) {
                overdueOnly = true; // Overdue is derived from due date + balance, not a stored state
            } else {
                clauses.add('Invoice_Status__c = :status');
                binds.put('status', c.status.trim());
            }
        }
        if (c.dueDateFrom != null) {
            clauses.add('Due_Date__c >= :dueDateFrom');
            binds.put('dueDateFrom', c.dueDateFrom);
        }
        if (c.dueDateTo != null) {
            clauses.add('Due_Date__c <= :dueDateTo');
            binds.put('dueDateTo', c.dueDateTo);
        }
        if (c.invoiceDateFrom != null) {
            clauses.add('Invoice_Date__c >= :invoiceDateFrom');
            binds.put('invoiceDateFrom', c.invoiceDateFrom);
        }
        if (c.invoiceDateTo != null) {
            clauses.add('Invoice_Date__c <= :invoiceDateTo');
            binds.put('invoiceDateTo', c.invoiceDateTo);
        }
        if (overdueOnly) {
            clauses.add('Due_Date__c < :today');
            clauses.add('Invoice_Status__c NOT IN (\'Paid\', \'Cancelled\')');
            binds.put('today', Date.today());
        }

        String soql = 'SELECT Id, Name, Account__c, Account__r.Name, Invoice_Amount__c, Invoice_Date__c, '
            + 'Due_Date__c, Invoice_Status__c, Description__c FROM Invoice__c'
            + (clauses.isEmpty() ? '' : ' WHERE ' + String.join(clauses, ' AND '))
            + ' ORDER BY Due_Date__c ASC, Name ASC LIMIT ' + (rowLimit + 1);

        List<Invoice__c> rows = (List<Invoice__c>) Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);

        SearchResult result = new SearchResult();
        if (rows.size() > rowLimit) {
            result.truncated = true;
            rows.remove(rows.size() - 1);
        }
        for (InvoiceCalculationService.InvoiceSnapshot s : InvoiceCalculationService.buildSnapshots(rows)) {
            if (!overdueOnly || s.isOverdue) {
                result.invoices.add(s);
            }
        }
        return result;
    }
}
