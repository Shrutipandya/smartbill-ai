/**
 * Agentforce action: Search Invoices.
 * Searches run per request (criteria differ), so the number of requests per call is capped
 * to stay far below the SOQL governor limit. Agents normally send one request at a time.
 */
public with sharing class InvoiceSearchAction {

    @TestVisible private static final Integer MAX_REQUESTS_PER_CALL = 20;

    public class Request {
        @InvocableVariable(label='Invoice Number' description='Full or partial invoice number, for example INV-1001.')
        public String invoiceNumber;
        @InvocableVariable(label='Customer Name' description='Full or partial customer (account) name.')
        public String customerName;
        @InvocableVariable(label='Invoice Status' description='Draft, Sent, Partially Paid, Paid, Overdue or Cancelled.')
        public String status;
        @InvocableVariable(label='Overdue Only' description='True to return only overdue invoices that still have an unpaid balance.')
        public Boolean overdueOnly;
        @InvocableVariable(label='Due Date From' description='Only invoices due on or after this date.')
        public Date dueDateFrom;
        @InvocableVariable(label='Due Date To' description='Only invoices due on or before this date.')
        public Date dueDateTo;
        @InvocableVariable(label='Max Results' description='Maximum rows to return. Default 25, maximum 100.')
        public Integer maxResults;
    }

    public class InvoiceRow {
        @InvocableVariable public String invoiceNumber;
        @InvocableVariable public String customerName;
        @InvocableVariable public Decimal invoiceAmount;
        @InvocableVariable public Decimal collectedAmount;
        @InvocableVariable public Decimal outstandingAmount;
        @InvocableVariable public Date dueDate;
        @InvocableVariable public String status;
        @InvocableVariable public Boolean isOverdue;
        @InvocableVariable public Integer daysOverdue;
    }

    public class Response {
        @InvocableVariable(description='True when the search ran successfully (even if no rows matched).')
        public Boolean success;
        @InvocableVariable(description='Plain-language outcome, including no-results and access messages.')
        public String message;
        @InvocableVariable public Integer resultCount;
        @InvocableVariable(description='True when more matching invoices exist than were returned.')
        public Boolean truncated;
        @InvocableVariable public List<InvoiceRow> invoices;
        @InvocableVariable(description='One verified line per invoice. Use this text for the answer.')
        public String summaryText;
    }

    @InvocableMethod(
        label='Search Invoices'
        description='Searches invoices the current user can access by invoice number, customer, status or due date and returns calculated balances.'
        category='SmartBill AI'
    )
    public static List<Response> searchInvoices(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null) {
            return responses;
        }
        for (Request req : requests) {
            if (responses.size() >= MAX_REQUESTS_PER_CALL) {
                responses.add(failure('Too many search requests were sent in one call.'));
            } else {
                responses.add(run(req));
            }
        }
        return responses;
    }

    public static InvoiceRow toRow(InvoiceCalculationService.InvoiceSnapshot s) {
        InvoiceRow row = new InvoiceRow();
        row.invoiceNumber = s.invoiceNumber;
        row.customerName = s.accountName;
        row.invoiceAmount = s.invoiceAmount;
        row.collectedAmount = s.collectedAmount;
        row.outstandingAmount = s.outstandingAmount;
        row.dueDate = s.dueDate;
        row.status = s.status;
        row.isOverdue = s.isOverdue;
        row.daysOverdue = s.daysOverdue;
        return row;
    }

    private static Response run(Request req) {
        try {
            InvoiceSearchService.Criteria c = new InvoiceSearchService.Criteria();
            if (req != null) {
                c.invoiceNumber = req.invoiceNumber;
                c.customerName = req.customerName;
                c.status = req.status;
                c.overdueOnly = req.overdueOnly == true;
                c.dueDateFrom = req.dueDateFrom;
                c.dueDateTo = req.dueDateTo;
                c.maxResults = req.maxResults;
            }
            InvoiceSearchService.SearchResult result = InvoiceSearchService.search(c);

            Response r = new Response();
            r.success = true;
            r.truncated = result.truncated;
            r.resultCount = result.invoices.size();
            r.invoices = new List<InvoiceRow>();
            if (result.invoices.isEmpty()) {
                r.message = 'No invoices were found matching the criteria.';
                r.summaryText = r.message;
                return r;
            }
            List<String> lines = new List<String>();
            for (InvoiceCalculationService.InvoiceSnapshot s : result.invoices) {
                r.invoices.add(toRow(s));
                lines.add(SmartBillUtil.describe(s));
            }
            r.message = 'Found ' + r.resultCount + ' invoice(s).'
                + (result.truncated ? ' More matching invoices exist; narrow the search to see them.' : '');
            r.summaryText = String.join(lines, '\n');
            return r;
        } catch (Exception e) {
            return failure(SmartBillUtil.safeMessage(e));
        }
    }

    private static Response failure(String message) {
        Response r = new Response();
        r.success = false;
        r.message = message;
        r.summaryText = message;
        r.resultCount = 0;
        r.truncated = false;
        r.invoices = new List<InvoiceRow>();
        return r;
    }
}
