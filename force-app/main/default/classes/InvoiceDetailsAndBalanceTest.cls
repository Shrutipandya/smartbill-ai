@IsTest
private class InvoiceDetailsAndBalanceTest {

    @TestSetup
    static void setup() {
        Account abc = SmartBillTestDataFactory.createAccount('ABC Technologies');
        SmartBillTestDataFactory.createAccount('ABC Technologies India');
        Account empty = SmartBillTestDataFactory.createAccount('Empty Customer');
        Invoice__c i1 = SmartBillTestDataFactory.createInvoice(abc.Id, 500, Date.today().addDays(-16), 'Sent');
        Invoice__c i2 = SmartBillTestDataFactory.createInvoice(abc.Id, 1200, Date.today().addDays(2), 'Sent');
        Invoice__c i3 = SmartBillTestDataFactory.createInvoice(abc.Id, 800, Date.today().addDays(9), 'Sent');
        Invoice__c i4 = SmartBillTestDataFactory.createInvoice(abc.Id, 7777, Date.today().addDays(-30), 'Cancelled');
        SmartBillTestDataFactory.createPayment(i2.Id, 500, 'Successful');
        SmartBillTestDataFactory.createPayment(i2.Id, 999, 'Failed');
        SmartBillTestDataFactory.createPayment(i3.Id, 800, 'Successful');
        Assert.isNotNull(empty.Id);
        Assert.isNotNull(i1.Id);
        Assert.isNotNull(i4.Id);
    }

    private static String numberFor(Decimal amount) {
        return [SELECT Name FROM Invoice__c WHERE Invoice_Amount__c = :amount LIMIT 1].Name;
    }

    @IsTest
    static void detailsReturnAmountsAndPaymentHistory() {
        InvoiceDetailsAction.Request req = new InvoiceDetailsAction.Request();
        req.invoiceNumber = ' ' + numberFor(1200).toLowerCase() + ' ';
        InvoiceDetailsAction.Response r = InvoiceDetailsAction.getInvoiceDetails(new List<InvoiceDetailsAction.Request>{ req })[0];
        Assert.isTrue(r.success, r.message);
        SmartBillTestDataFactory.assertMoney(1200, r.invoiceAmount, 'amount');
        SmartBillTestDataFactory.assertMoney(500, r.collectedAmount, 'failed payment must not count');
        SmartBillTestDataFactory.assertMoney(700, r.outstandingAmount, 'outstanding');
        Assert.areEqual(2, r.payments.size(), 'history lists every payment');
        Assert.isFalse(r.isOverdue);
        Assert.isTrue(r.summaryText.contains('Failed'));
    }

    @IsTest
    static void detailsHandleMissingBlankAndBulkRequests() {
        InvoiceDetailsAction.Request missing = new InvoiceDetailsAction.Request();
        missing.invoiceNumber = 'INV-NOPE';
        InvoiceDetailsAction.Request blank = new InvoiceDetailsAction.Request();
        InvoiceDetailsAction.Request good = new InvoiceDetailsAction.Request();
        good.invoiceNumber = numberFor(500);

        Integer before = Limits.getQueries();
        List<InvoiceDetailsAction.Response> rs = InvoiceDetailsAction.getInvoiceDetails(
            new List<InvoiceDetailsAction.Request>{ missing, blank, good });
        Assert.areEqual(3, rs.size());
        Assert.isFalse(rs[0].success);
        Assert.isTrue(rs[0].message.contains('not found'));
        Assert.isFalse(rs[1].success);
        Assert.isTrue(rs[2].success);
        Assert.isTrue(rs[2].isOverdue);
        Assert.isTrue(Limits.getQueries() - before <= 4, 'bulk details must not query per request');
    }

    @IsTest
    static void balanceExcludesCancelledAndFailedPayments() {
        InvoiceBalanceAction.Request req = new InvoiceBalanceAction.Request();
        req.customerName = 'ABC Technologies';
        InvoiceBalanceAction.Response r = InvoiceBalanceAction.calculateOutstanding(new List<InvoiceBalanceAction.Request>{ req })[0];
        Assert.isTrue(r.success, r.message);
        Assert.areEqual('ABC Technologies', r.customerName, 'exact match wins over ABC Technologies India');
        Assert.areEqual(3, r.invoiceCount);
        SmartBillTestDataFactory.assertMoney(2500, r.totalInvoiced, 'invoiced');
        SmartBillTestDataFactory.assertMoney(1300, r.totalCollected, 'collected');
        SmartBillTestDataFactory.assertMoney(1200, r.totalOutstanding, 'outstanding');
        Assert.areEqual(1, r.overdueInvoiceCount);
        SmartBillTestDataFactory.assertMoney(500, r.totalOverdueOutstanding, 'overdue outstanding');
        Assert.areEqual(1, r.overdueInvoices.size());
    }

    @IsTest
    static void balanceForCustomerWithoutInvoicesIsZero() {
        InvoiceBalanceAction.Request req = new InvoiceBalanceAction.Request();
        req.customerName = 'Empty Customer';
        InvoiceBalanceAction.Response r = InvoiceBalanceAction.calculateOutstanding(new List<InvoiceBalanceAction.Request>{ req })[0];
        Assert.isTrue(r.success);
        Assert.areEqual(0, r.invoiceCount);
        SmartBillTestDataFactory.assertMoney(0, r.totalOutstanding, 'zero totals');
    }

    @IsTest
    static void balanceExplainsUnknownAndAmbiguousCustomers() {
        InvoiceBalanceAction.Request unknown = new InvoiceBalanceAction.Request();
        unknown.customerName = 'No Such Customer';
        InvoiceBalanceAction.Request ambiguous = new InvoiceBalanceAction.Request();
        ambiguous.customerName = 'ABC';
        InvoiceBalanceAction.Request blank = new InvoiceBalanceAction.Request();
        List<InvoiceBalanceAction.Response> rs = InvoiceBalanceAction.calculateOutstanding(
            new List<InvoiceBalanceAction.Request>{ unknown, ambiguous, blank });
        Assert.isFalse(rs[0].success);
        Assert.isTrue(rs[0].message.contains('No customer was found'));
        Assert.isFalse(rs[1].success);
        Assert.isTrue(rs[1].message.contains('Multiple customers match'));
        Assert.isFalse(rs[2].success);
    }

    @IsTest
    static void noAccessUserCannotReadDetails() {
        User u = SmartBillTestDataFactory.createUser('NoAccessDetails', false);
        System.runAs(u) {
            InvoiceDetailsAction.Request req = new InvoiceDetailsAction.Request();
            req.invoiceNumber = 'INV-1001';
            InvoiceDetailsAction.Response r = InvoiceDetailsAction.getInvoiceDetails(new List<InvoiceDetailsAction.Request>{ req })[0];
            Assert.isFalse(r.success);
            Assert.isNull(r.invoiceAmount, 'no financial data may leak');
        }
    }
}
