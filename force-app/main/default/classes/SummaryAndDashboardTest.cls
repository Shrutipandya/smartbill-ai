@IsTest
private class SummaryAndDashboardTest {

    private class StubGenerator implements CustomerSummaryService.SummaryGenerator {
        public String lastFacts;
        public String generate(String customerName, String reportingPeriod, String verifiedFacts) {
            lastFacts = verifiedFacts;
            return 'Stub summary for ' + customerName;
        }
    }

    private class FailingGenerator implements CustomerSummaryService.SummaryGenerator {
        public String generate(String customerName, String reportingPeriod, String verifiedFacts) {
            throw new CalloutException('template unavailable');
        }
    }

    @TestSetup
    static void setup() {
        Account a = SmartBillTestDataFactory.createAccount('Summary Co');
        Invoice__c i1 = SmartBillTestDataFactory.createInvoice(a.Id, 1000, Date.today().addDays(-10), 'Sent');
        Invoice__c i2 = SmartBillTestDataFactory.createInvoice(a.Id, 400, Date.today().addDays(10), 'Sent');
        SmartBillTestDataFactory.createInvoice(a.Id, 5000, Date.today().addDays(-10), 'Cancelled');
        SmartBillTestDataFactory.createPayment(i1.Id, 250, 'Successful');
        SmartBillTestDataFactory.createPayment(i2.Id, 400, 'Successful');
    }

    @IsTest
    static void summaryUsesVerifiedFactsAndTemplateText() {
        StubGenerator stub = new StubGenerator();
        CustomerSummaryService.generator = stub;
        CustomerSummaryAction.Request req = new CustomerSummaryAction.Request();
        req.customerName = 'Summary Co';
        CustomerSummaryAction.Response r = CustomerSummaryAction.summarize(new List<CustomerSummaryAction.Request>{ req })[0];

        Assert.isTrue(r.success, r.message);
        Assert.areEqual('Stub summary for Summary Co', r.summary);
        Assert.isTrue(stub.lastFacts.contains('Total invoiced: ' + SmartBillUtil.formatMoney(1400)), 'cancelled invoice excluded from facts');
        Assert.isTrue(stub.lastFacts.contains('Total collected (successful payments only): ' + SmartBillUtil.formatMoney(650)));
        Assert.isTrue(stub.lastFacts.contains('Total outstanding (all open balances): ' + SmartBillUtil.formatMoney(750)));
        Assert.isTrue(stub.lastFacts.contains('Of which overdue: ' + SmartBillUtil.formatMoney(750)));
    }

    @IsTest
    static void summaryFallsBackToFactsWhenTemplateFails() {
        CustomerSummaryService.generator = new FailingGenerator();
        CustomerSummaryAction.Request req = new CustomerSummaryAction.Request();
        req.customerName = 'Summary Co';
        req.monthsBack = 100;
        CustomerSummaryAction.Response r = CustomerSummaryAction.summarize(new List<CustomerSummaryAction.Request>{ req })[0];
        Assert.isTrue(r.success);
        Assert.isNull(r.summary);
        Assert.isFalse(String.isBlank(r.verifiedFacts));
        Assert.isTrue(r.message.contains('unavailable'));
    }

    @IsTest
    static void summaryReportsUnknownCustomer() {
        CustomerSummaryService.generator = new StubGenerator();
        CustomerSummaryAction.Request req = new CustomerSummaryAction.Request();
        req.customerName = 'Nobody Inc';
        CustomerSummaryAction.Response r = CustomerSummaryAction.summarize(new List<CustomerSummaryAction.Request>{ req })[0];
        Assert.isFalse(r.success);
        Assert.isTrue(r.message.contains('No customer'));
    }

    @IsTest
    static void dashboardReturnsKpisRowsAndPayments() {
        InvoiceDashboardController.DashboardData d = InvoiceDashboardController.getDashboardData();
        Assert.areEqual(2, d.kpis.invoiceCount, 'cancelled excluded from KPI');
        SmartBillTestDataFactory.assertMoney(1400, d.kpis.totalInvoiced, 'invoiced');
        SmartBillTestDataFactory.assertMoney(650, d.kpis.totalCollected, 'collected');
        SmartBillTestDataFactory.assertMoney(750, d.kpis.totalOutstanding, 'outstanding');
        Assert.areEqual(1, d.kpis.overdueCount);
        Assert.areEqual(3, d.invoices.size());
        Assert.areEqual(2, d.recentPayments.size());
        Assert.isFalse(String.isBlank(d.currencyCode));
        Boolean sawOverdue = false;
        for (InvoiceDashboardController.InvoiceRow row : d.invoices) {
            if (row.isOverdue) {
                sawOverdue = true;
                Assert.areEqual('Overdue', row.displayStatus);
            }
        }
        Assert.isTrue(sawOverdue);
    }

    @IsTest
    static void dashboardDeniesUserWithoutAccess() {
        User u = SmartBillTestDataFactory.createUser('NoAccessDash', false);
        System.runAs(u) {
            try {
                InvoiceDashboardController.getDashboardData();
                Assert.fail('expected access denial');
            } catch (AuraHandledException e) {
                Assert.isFalse(String.isBlank(e.getMessage()));
                Assert.isFalse(e.getMessage().contains('Script-thrown'));
            }
        }
    }

    @IsTest
    static void utilityHelpers() {
        Assert.areEqual('INV-1', SmartBillUtil.normalizeInvoiceNumber(' inv-1 '));
        Assert.isNull(SmartBillUtil.normalizeInvoiceNumber('  '));
        Assert.areEqual('\\%\\_', SmartBillUtil.escapeLike('%_'));
        Assert.areEqual('n/a', SmartBillUtil.formatDate(null));
        Assert.isTrue(SmartBillUtil.safeMessage(new QueryException('x')).contains('access'));
        Assert.isFalse(SmartBillUtil.safeMessage(new CalloutException('secret')).contains('secret'));
    }
}
