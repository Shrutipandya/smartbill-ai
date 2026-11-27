/**
 * Gathers verified facts for a customer and period, then asks the Customer_Payment_Summary prompt
 * template to describe them. All numbers come from InvoiceCalculationService; the model only writes prose.
 */
public with sharing class CustomerSummaryService {

    public static final String TEMPLATE_NAME = 'Customer_Payment_Summary';

    public interface SummaryGenerator {
        String generate(String customerName, String reportingPeriod, String verifiedFacts);
    }

    /** Default generator: invokes the Prompt Builder template through Connect API. */
    public class PromptTemplateGenerator implements SummaryGenerator {
        public String generate(String customerName, String reportingPeriod, String verifiedFacts) {
            ConnectApi.EinsteinPromptTemplateGenerationsInput input = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
            input.isPreview = false;
            input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
            input.additionalConfig.applicationName = 'PromptBuilderPreview';
            input.inputParams = new Map<String, ConnectApi.WrappedValue>();
            input.inputParams.put('Input:customerName', wrap(customerName));
            input.inputParams.put('Input:reportingPeriod', wrap(reportingPeriod));
            input.inputParams.put('Input:verifiedFacts', wrap(verifiedFacts));

            ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out =
                ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(TEMPLATE_NAME, input);
            if (out == null || out.generations == null || out.generations.isEmpty()) {
                return null;
            }
            return out.generations[0].text;
        }

        private ConnectApi.WrappedValue wrap(String value) {
            ConnectApi.WrappedValue w = new ConnectApi.WrappedValue();
            w.value = value;
            return w;
        }
    }

    @TestVisible private static SummaryGenerator generator = new PromptTemplateGenerator();

    public static String generate(String customerName, String reportingPeriod, String verifiedFacts) {
        return generator.generate(customerName, reportingPeriod, verifiedFacts);
    }

    public static String buildFacts(Account customer, Date startDate, Date endDate) {
        List<Invoice__c> invoices = [
            SELECT Id, Name, Account__c, Account__r.Name, Invoice_Amount__c, Invoice_Date__c,
                   Due_Date__c, Invoice_Status__c, Description__c
            FROM Invoice__c
            WHERE Account__c = :customer.Id AND Invoice_Date__c >= :startDate AND Invoice_Date__c <= :endDate
            WITH USER_MODE
            ORDER BY Invoice_Date__c ASC
            LIMIT 500
        ];
        List<InvoiceCalculationService.InvoiceSnapshot> snapshots = InvoiceCalculationService.buildSnapshots(invoices);
        InvoiceCalculationService.Totals t = InvoiceCalculationService.summarize(snapshots);

        List<String> lines = new List<String>();
        lines.add('Customer: ' + customer.Name);
        lines.add('Reporting period (by invoice date): ' + startDate + ' to ' + endDate);
        lines.add('Non-cancelled invoices in period: ' + t.invoiceCount);
        lines.add('Fully paid invoices: ' + t.paidCount);
        lines.add('Overdue invoices: ' + t.overdueCount);
        lines.add('Total invoiced: ' + SmartBillUtil.formatMoney(t.totalInvoiced));
        lines.add('Total collected (successful payments only): ' + SmartBillUtil.formatMoney(t.totalCollected));
        lines.add('Total outstanding (all open balances): ' + SmartBillUtil.formatMoney(t.totalOutstanding));
        lines.add('Of which overdue: ' + SmartBillUtil.formatMoney(t.totalOverdueOutstanding));
        lines.add('Invoices:');
        if (snapshots.isEmpty()) {
            lines.add('- none');
        }
        for (InvoiceCalculationService.InvoiceSnapshot s : snapshots) {
            lines.add('- ' + SmartBillUtil.describe(s));
        }

        List<Payment__c> payments = [
            SELECT Name, Invoice__r.Name, Payment_Amount__c, Payment_Date__c, Payment_Method__c, Payment_Status__c
            FROM Payment__c
            WHERE Invoice__r.Account__c = :customer.Id AND Payment_Date__c >= :startDate AND Payment_Date__c <= :endDate
            WITH USER_MODE
            ORDER BY Payment_Date__c DESC
            LIMIT 50
        ];
        lines.add('Payments dated in period (most recent 50):');
        if (payments.isEmpty()) {
            lines.add('- none');
        }
        for (Payment__c p : payments) {
            lines.add('- ' + p.Name + ' | ' + p.Invoice__r.Name + ' | ' + SmartBillUtil.formatMoney(p.Payment_Amount__c)
                + ' | ' + SmartBillUtil.formatDate(p.Payment_Date__c) + ' | ' + p.Payment_Method__c + ' | ' + p.Payment_Status__c);
        }
        return String.join(lines, '\n');
    }
}
