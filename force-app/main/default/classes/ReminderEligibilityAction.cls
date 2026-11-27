/**
 * Used by the Generate_Invoice_Reminder flow. Validates that an accessible invoice exists, is not
 * Paid or Cancelled and has an outstanding balance, and drafts a default reminder message.
 * Bulk-safe: two queries for any number of requests.
 */
public with sharing class ReminderEligibilityAction {

    public class Request {
        @InvocableVariable(label='Invoice Number' required=true)
        public String invoiceNumber;
    }

    public class Response {
        @InvocableVariable public Boolean found;
        @InvocableVariable public Boolean eligible;
        @InvocableVariable public Id invoiceId;
        @InvocableVariable public Id accountId;
        @InvocableVariable public String invoiceNumber;
        @InvocableVariable public Decimal outstandingAmount;
        @InvocableVariable public String message;
        @InvocableVariable public String defaultMessage;
    }

    @InvocableMethod(
        label='Check Reminder Eligibility'
        description='Checks whether a payment reminder can be created for an invoice and drafts the default message.'
        category='SmartBill AI'
    )
    public static List<Response> check(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null) {
            return responses;
        }
        Map<String, InvoiceCalculationService.InvoiceSnapshot> byNumber = new Map<String, InvoiceCalculationService.InvoiceSnapshot>();
        String failureMessage;
        try {
            Set<String> numbers = new Set<String>();
            for (Request req : requests) {
                String n = req == null ? null : SmartBillUtil.normalizeInvoiceNumber(req.invoiceNumber);
                if (n != null) {
                    numbers.add(n);
                }
            }
            if (!numbers.isEmpty()) {
                List<Invoice__c> invoices = [
                    SELECT Id, Name, Account__c, Account__r.Name, Invoice_Amount__c, Invoice_Date__c,
                           Due_Date__c, Invoice_Status__c, Description__c
                    FROM Invoice__c
                    WHERE Name IN :numbers
                    WITH USER_MODE
                    LIMIT 200
                ];
                for (InvoiceCalculationService.InvoiceSnapshot s : InvoiceCalculationService.buildSnapshots(invoices)) {
                    byNumber.put(s.invoiceNumber.toUpperCase(), s);
                }
            }
        } catch (Exception e) {
            failureMessage = SmartBillUtil.safeMessage(e);
        }
        for (Request req : requests) {
            String n = req == null ? null : SmartBillUtil.normalizeInvoiceNumber(req.invoiceNumber);
            responses.add(evaluate(n, byNumber.get(n == null ? '' : n), failureMessage));
        }
        return responses;
    }

    private static Response evaluate(String n, InvoiceCalculationService.InvoiceSnapshot s, String failureMessage) {
        Response r = new Response();
        r.found = false;
        r.eligible = false;
        if (failureMessage != null) {
            r.message = failureMessage;
        } else if (n == null) {
            r.message = 'Please provide an invoice number.';
        } else if (s == null) {
            r.message = 'Invoice ' + n + ' was not found, or you do not have access to it.';
        } else {
            r.found = true;
            r.invoiceId = s.invoiceId;
            r.accountId = s.accountId;
            r.invoiceNumber = s.invoiceNumber;
            r.outstandingAmount = s.outstandingAmount;
            if (s.status == InvoiceCalculationService.STATUS_CANCELLED) {
                r.message = 'Invoice ' + s.invoiceNumber + ' is cancelled, so a payment reminder cannot be created.';
            } else if (s.status == InvoiceCalculationService.STATUS_PAID || s.outstandingAmount <= 0) {
                r.message = 'Invoice ' + s.invoiceNumber + ' has no outstanding balance, so a payment reminder cannot be created.';
            } else {
                r.eligible = true;
                r.message = 'Invoice ' + s.invoiceNumber + ' is eligible for a payment reminder.';
                r.defaultMessage = draftMessage(s);
            }
        }
        return r;
    }

    @TestVisible
    private static String draftMessage(InvoiceCalculationService.InvoiceSnapshot s) {
        String text = 'Dear ' + (s.accountName == null ? 'Customer' : s.accountName) + ',\n\n'
            + 'This is a friendly reminder that invoice ' + s.invoiceNumber + ' for '
            + SmartBillUtil.formatMoney(s.invoiceAmount) + ' has an outstanding balance of '
            + SmartBillUtil.formatMoney(s.outstandingAmount)
            + (s.dueDate == null ? '' : ', due on ' + SmartBillUtil.formatDate(s.dueDate));
        if (s.isOverdue) {
            text += ' (now overdue by ' + s.daysOverdue + ' day(s))';
        }
        text += '. Please arrange payment at your earliest convenience, or contact us if you have already paid '
            + 'or have any questions.\n\nThank you,\nTechNova Solutions Finance Team';
        return text;
    }
}
