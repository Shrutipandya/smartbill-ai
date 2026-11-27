/**
 * Small shared helpers: input normalisation, formatting and safe error messages.
 */
public with sharing class SmartBillUtil {

    public static String normalizeInvoiceNumber(String value) {
        return String.isBlank(value) ? null : value.trim().toUpperCase();
    }

    /** Escapes SOQL LIKE wildcards so user input is matched literally. */
    public static String escapeLike(String value) {
        if (value == null) {
            return '';
        }
        return value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
    }

    public static String formatMoney(Decimal value) {
        Decimal d = value == null ? 0 : value.setScale(2, RoundingMode.HALF_UP);
        return UserInfo.getDefaultCurrency() + ' ' + d.toPlainString();
    }

    public static String formatDate(Date value) {
        return value == null ? 'n/a' : String.valueOf(value);
    }

    /** One-line, human-readable description of an invoice for agent responses. */
    public static String describe(InvoiceCalculationService.InvoiceSnapshot s) {
        String line = s.invoiceNumber + ' | ' + (s.accountName == null ? 'Unknown customer' : s.accountName)
            + ' | Invoice ' + formatMoney(s.invoiceAmount)
            + ' | Collected ' + formatMoney(s.collectedAmount)
            + ' | Outstanding ' + formatMoney(s.outstandingAmount)
            + ' | Due ' + formatDate(s.dueDate)
            + ' | Status ' + s.status;
        if (s.isOverdue == true) {
            line += ' | OVERDUE by ' + s.daysOverdue + ' day(s)';
        }
        return line;
    }

    /** Converts any exception into a message that never leaks stack traces, IDs or record data. */
    public static String safeMessage(Exception e) {
        if (e instanceof QueryException || e instanceof NoAccessException) {
            return 'You do not have access to the requested invoice data, or it could not be retrieved.';
        }
        return 'The request could not be completed. Please try again or contact your administrator.';
    }
}
