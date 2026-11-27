/**
 * Agentforce action: Calculate Outstanding. Totals per customer, excluding Cancelled invoices,
 * counting only Successful payments, plus the list of overdue invoices.
 * Customer resolution and invoice retrieval run per request; the per-call request cap keeps this
 * well within governor limits for agent use.
 */
public with sharing class InvoiceBalanceAction {

    @TestVisible private static final Integer MAX_REQUESTS_PER_CALL = 20;
    private static final Integer MAX_OVERDUE_ROWS = 25;

    public class Request {
        @InvocableVariable(label='Customer Name' description='Customer (account) name.' required=true)
        public String customerName;
    }

    public class Response {
        @InvocableVariable public Boolean success;
        @InvocableVariable public String message;
        @InvocableVariable public String customerName;
        @InvocableVariable public Integer invoiceCount;
        @InvocableVariable public Decimal totalInvoiced;
        @InvocableVariable public Decimal totalCollected;
        @InvocableVariable(description='Total outstanding across all non-cancelled invoices (including overdue).')
        public Decimal totalOutstanding;
        @InvocableVariable public Integer overdueInvoiceCount;
        @InvocableVariable(description='Outstanding balance on overdue invoices only.')
        public Decimal totalOverdueOutstanding;
        @InvocableVariable public List<InvoiceSearchAction.InvoiceRow> overdueInvoices;
        @InvocableVariable(description='Verified totals text. Use this text for the answer.')
        public String summaryText;
    }

    @InvocableMethod(
        label='Calculate Outstanding'
        description='Calculates total invoiced, collected and outstanding amounts for a customer and lists overdue invoices. Uses successful payments only and excludes cancelled invoices.'
        category='SmartBill AI'
    )
    public static List<Response> calculateOutstanding(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null) {
            return responses;
        }
        for (Request req : requests) {
            if (responses.size() >= MAX_REQUESTS_PER_CALL) {
                responses.add(failure('Too many requests were sent in one call.'));
            } else {
                responses.add(run(req));
            }
        }
        return responses;
    }

    private static Response run(Request req) {
        try {
            CustomerResolver.Resolution res = CustomerResolver.resolve(req == null ? null : req.customerName);
            if (res.account == null) {
                return failure(res.message);
            }
            List<Invoice__c> invoices = [
                SELECT Id, Name, Account__c, Account__r.Name, Invoice_Amount__c, Invoice_Date__c,
                       Due_Date__c, Invoice_Status__c, Description__c
                FROM Invoice__c
                WHERE Account__c = :res.account.Id
                WITH USER_MODE
                ORDER BY Due_Date__c ASC
                LIMIT 2000
            ];
            List<InvoiceCalculationService.InvoiceSnapshot> snapshots = InvoiceCalculationService.buildSnapshots(invoices);
            InvoiceCalculationService.Totals t = InvoiceCalculationService.summarize(snapshots);

            Response r = new Response();
            r.success = true;
            r.customerName = res.account.Name;
            r.invoiceCount = t.invoiceCount;
            r.totalInvoiced = t.totalInvoiced;
            r.totalCollected = t.totalCollected;
            r.totalOutstanding = t.totalOutstanding;
            r.overdueInvoiceCount = t.overdueCount;
            r.totalOverdueOutstanding = t.totalOverdueOutstanding;
            r.overdueInvoices = new List<InvoiceSearchAction.InvoiceRow>();

            List<String> lines = new List<String>();
            lines.add('Customer: ' + res.account.Name);
            if (invoices.isEmpty()) {
                r.message = res.account.Name + ' has no invoices you can access. All totals are zero.';
                lines.add(r.message);
            } else {
                r.message = 'Totals calculated for ' + t.invoiceCount + ' non-cancelled invoice(s).';
                lines.add('Non-cancelled invoices: ' + t.invoiceCount);
                lines.add('Total invoiced: ' + SmartBillUtil.formatMoney(t.totalInvoiced));
                lines.add('Total collected (successful payments only): ' + SmartBillUtil.formatMoney(t.totalCollected));
                lines.add('Total outstanding: ' + SmartBillUtil.formatMoney(t.totalOutstanding));
                lines.add('Overdue invoices: ' + t.overdueCount + ' with ' + SmartBillUtil.formatMoney(t.totalOverdueOutstanding) + ' overdue');
                for (InvoiceCalculationService.InvoiceSnapshot s : snapshots) {
                    if (s.isOverdue && r.overdueInvoices.size() < MAX_OVERDUE_ROWS) {
                        r.overdueInvoices.add(InvoiceSearchAction.toRow(s));
                        lines.add('- ' + SmartBillUtil.describe(s));
                    }
                }
            }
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
        r.overdueInvoices = new List<InvoiceSearchAction.InvoiceRow>();
        return r;
    }
}
