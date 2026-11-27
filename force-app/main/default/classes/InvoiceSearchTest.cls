@IsTest
private class InvoiceSearchTest {

    @TestSetup
    static void setup() {
        Account abc = SmartBillTestDataFactory.createAccount('ABC Technologies');
        Account xyz = SmartBillTestDataFactory.createAccount('XYZ Solutions');
        Invoice__c i1 = SmartBillTestDataFactory.createInvoice(abc.Id, 500, Date.today().addDays(-16), 'Sent');
        Invoice__c i2 = SmartBillTestDataFactory.createInvoice(abc.Id, 1200, Date.today().addDays(2), 'Sent');
        Invoice__c i3 = SmartBillTestDataFactory.createInvoice(abc.Id, 800, Date.today().addDays(9), 'Sent');
        SmartBillTestDataFactory.createInvoice(xyz.Id, 2000, Date.today().addDays(19), 'Sent');
        SmartBillTestDataFactory.createPayment(i2.Id, 500, 'Successful');
        SmartBillTestDataFactory.createPayment(i3.Id, 800, 'Successful');
    }

    private static InvoiceSearchAction.Response search(InvoiceSearchAction.Request req) {
        return InvoiceSearchAction.searchInvoices(new List<InvoiceSearchAction.Request>{ req })[0];
    }

    @IsTest
    static void searchByCustomerReturnsAllCustomerInvoices() {
        InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
        req.customerName = 'abc tech';
        InvoiceSearchAction.Response r = search(req);
        Assert.isTrue(r.success);
        Assert.areEqual(3, r.resultCount);
        Assert.isTrue(r.summaryText.contains('ABC Technologies'));
    }

    @IsTest
    static void searchByInvoiceNumberFindsMatch() {
        Invoice__c sample = [SELECT Name FROM Invoice__c WHERE Account__r.Name = 'XYZ Solutions' LIMIT 1];
        InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
        req.invoiceNumber = sample.Name.toLowerCase();
        InvoiceSearchAction.Response r = search(req);
        Assert.areEqual(1, r.resultCount);
        Assert.areEqual(sample.Name, r.invoices[0].invoiceNumber);
        SmartBillTestDataFactory.assertMoney(2000, r.invoices[0].outstandingAmount, 'outstanding');
    }

    @IsTest
    static void unknownInvoiceReturnsClearNoResultsMessage() {
        InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
        req.invoiceNumber = 'INV-9999999';
        InvoiceSearchAction.Response r = search(req);
        Assert.isTrue(r.success);
        Assert.areEqual(0, r.resultCount);
        Assert.isTrue(r.message.contains('No invoices were found'));
    }

    @IsTest
    static void overdueOnlyReturnsPastDueInvoicesWithBalance() {
        InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
        req.customerName = 'ABC Technologies';
        req.overdueOnly = true;
        InvoiceSearchAction.Response r = search(req);
        Assert.areEqual(1, r.resultCount);
        Assert.isTrue(r.invoices[0].isOverdue);
        Assert.areEqual(16, r.invoices[0].daysOverdue);
    }

    @IsTest
    static void statusOverdueIsTreatedAsDerivedOverdue() {
        InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
        req.status = 'Overdue';
        Assert.areEqual(1, search(req).resultCount);
    }

    @IsTest
    static void statusAndDateFiltersApply() {
        InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
        req.status = 'Paid';
        Assert.areEqual(1, search(req).resultCount, 'one invoice auto-marked Paid by the trigger');

        InvoiceSearchAction.Request dates = new InvoiceSearchAction.Request();
        dates.dueDateFrom = Date.today().addDays(1);
        dates.dueDateTo = Date.today().addDays(10);
        Assert.areEqual(2, search(dates).resultCount);
    }

    @IsTest
    static void maxResultsTruncatesAndFlags() {
        InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
        req.maxResults = 2;
        InvoiceSearchAction.Response r = search(req);
        Assert.areEqual(2, r.resultCount);
        Assert.isTrue(r.truncated);
    }

    @IsTest
    static void wildcardCharactersAreMatchedLiterally() {
        InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
        req.customerName = '%';
        Assert.areEqual(0, search(req).resultCount);
    }

    @IsTest
    static void nullRequestListsInvoicesAndNullListIsSafe() {
        Assert.isTrue(InvoiceSearchAction.searchInvoices(null).isEmpty());
        InvoiceSearchAction.Response r = InvoiceSearchAction.searchInvoices(new List<InvoiceSearchAction.Request>{ null })[0];
        Assert.isTrue(r.success);
    }

    @IsTest
    static void financeUserCanSearch() {
        User u = SmartBillTestDataFactory.createUser('FinanceSearch', true);
        System.runAs(u) {
            InvoiceSearchAction.Request req = new InvoiceSearchAction.Request();
            InvoiceSearchAction.Response r = search(req);
            Assert.isTrue(r.success, r.message);
            Assert.isTrue(r.resultCount > 0, 'finance user should see invoices');
        }
    }

    @IsTest
    static void userWithoutPermissionSetGetsSafeDenial() {
        User u = SmartBillTestDataFactory.createUser('NoAccessSearch', false);
        System.runAs(u) {
            InvoiceSearchAction.Response r = search(new InvoiceSearchAction.Request());
            Assert.isFalse(r.success, 'user without object access must be denied');
            Assert.isFalse(String.isBlank(r.message));
            Assert.isFalse(r.message.contains('Exception'), 'no internal details leaked');
        }
    }
}
