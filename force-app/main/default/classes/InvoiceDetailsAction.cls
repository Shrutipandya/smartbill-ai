/**
 * Agentforce action: Get Invoice Details. Fully bulk-safe: one invoice query and one payment query
 * for all requests in the call.
 */
public with sharing class InvoiceDetailsAction {

    public class Request {
        @InvocableVariable(label='Invoice Number' description='Exact invoice number, for example INV-1001.' required=true)
        public String invoiceNumber;
    }

    public class PaymentRow {
        @InvocableVariable public String paymentNumber;
        @InvocableVariable public Decimal amount;
        @InvocableVariable public Date paymentDate;
        @InvocableVariable public String method;
        @InvocableVariable public String status;
    }

    public class Response {
        @InvocableVariable public Boolean success;
        @InvocableVariable public String message;
        @InvocableVariable public String invoiceNumber;
        @InvocableVariable public String customerName;
        @InvocableVariable public Decimal invoiceAmount;
        @InvocableVariable(description='Sum of Successful payments only.')
        public Decimal collectedAmount;
        @InvocableVariable public Decimal outstandingAmount;
        @InvocableVariable public Date invoiceDate;
        @InvocableVariable public Date dueDate;
        @InvocableVariable public String status;
        @InvocableVariable public Boolean isOverdue;
        @InvocableVariable public Integer daysOverdue;
        @InvocableVariable public List<PaymentRow> payments;
        @InvocableVariable(description='Verified invoice and payment history text. Use this text for the answer.')
        public String summaryText;
    }

    @InvocableMethod(
        label='Get Invoice Details'
        description='Returns invoice amount, due date, status, collected and outstanding amounts and payment history for an invoice number.'
        category='SmartBill AI'
    )
    public static List<Response> getInvoiceDetails(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null) {
            return responses;
        }
        Map<String, InvoiceDetailsService.InvoiceDetails> found = new Map<String, InvoiceDetailsService.InvoiceDetails>();
        String failureMessage;
        try {
            Set<String> numbers = new Set<String>();
            for (Request req : requests) {
                String n = req == null ? null : SmartBillUtil.normalizeInvoiceNumber(req.invoiceNumber);
                if (n != null) {
                    numbers.add(n);
                }
            }
            found = InvoiceDetailsService.getByInvoiceNumbers(numbers);
        } catch (Exception e) {
            failureMessage = SmartBillUtil.safeMessage(e);
        }
        for (Request req : requests) {
            String n = req == null ? null : SmartBillUtil.normalizeInvoiceNumber(req.invoiceNumber);
            if (failureMessage != null) {
                responses.add(failure(failureMessage));
            } else if (n == null) {
                responses.add(failure('Please provide an invoice number.'));
            } else if (!found.containsKey(n)) {
                responses.add(failure('Invoice ' + n + ' was not found, or you do not have access to it.'));
            } else {
                responses.add(build(found.get(n)));
            }
        }
        return responses;
    }

    private static Response build(InvoiceDetailsService.InvoiceDetails d) {
        InvoiceCalculationService.InvoiceSnapshot s = d.invoice;
        Response r = new Response();
        r.success = true;
        r.message = 'Invoice ' + s.invoiceNumber + ' retrieved.';
        r.invoiceNumber = s.invoiceNumber;
        r.customerName = s.accountName;
        r.invoiceAmount = s.invoiceAmount;
        r.collectedAmount = s.collectedAmount;
        r.outstandingAmount = s.outstandingAmount;
        r.invoiceDate = s.invoiceDate;
        r.dueDate = s.dueDate;
        r.status = s.status;
        r.isOverdue = s.isOverdue;
        r.daysOverdue = s.daysOverdue;
        r.payments = new List<PaymentRow>();

        List<String> lines = new List<String>{ SmartBillUtil.describe(s) };
        if (s.isOverpaid == true) {
            lines.add('Note: successful payments exceed the invoice amount.');
        }
        if (d.payments.isEmpty()) {
            lines.add('Payment history: no payments recorded.');
        } else {
            lines.add('Payment history (only Successful payments count toward the collected amount):');
            for (InvoiceDetailsService.PaymentInfo p : d.payments) {
                PaymentRow row = new PaymentRow();
                row.paymentNumber = p.paymentNumber;
                row.amount = p.amount;
                row.paymentDate = p.paymentDate;
                row.method = p.method;
                row.status = p.status;
                r.payments.add(row);
                lines.add('- ' + p.paymentNumber + ' | ' + SmartBillUtil.formatMoney(p.amount) + ' | '
                    + SmartBillUtil.formatDate(p.paymentDate) + ' | ' + p.method + ' | ' + p.status);
            }
        }
        r.summaryText = String.join(lines, '\n');
        return r;
    }

    private static Response failure(String message) {
        Response r = new Response();
        r.success = false;
        r.message = message;
        r.summaryText = message;
        r.payments = new List<PaymentRow>();
        return r;
    }
}
