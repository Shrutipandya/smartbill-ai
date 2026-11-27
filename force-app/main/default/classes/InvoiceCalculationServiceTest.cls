@IsTest
private class InvoiceCalculationServiceTest {

    @IsTest
    static void outstandingIsAmountMinusCollected() {
        SmartBillTestDataFactory.assertMoney(3000, InvoiceCalculationService.calculateOutstanding('Sent', 5000, 2000), 'partial payments');
        SmartBillTestDataFactory.assertMoney(5000, InvoiceCalculationService.calculateOutstanding('Sent', 5000, 0), 'no payments');
        SmartBillTestDataFactory.assertMoney(5000, InvoiceCalculationService.calculateOutstanding('Sent', 5000, null), 'null collected');
        SmartBillTestDataFactory.assertMoney(0, InvoiceCalculationService.calculateOutstanding('Sent', 5000, 5000), 'exact payment');
    }

    @IsTest
    static void overpaymentNeverGoesNegativeAndCancelledIsZero() {
        SmartBillTestDataFactory.assertMoney(0, InvoiceCalculationService.calculateOutstanding('Sent', 100, 150), 'overpayment');
        SmartBillTestDataFactory.assertMoney(0, InvoiceCalculationService.calculateOutstanding('Cancelled', 100, 0), 'cancelled');
        SmartBillTestDataFactory.assertMoney(0, InvoiceCalculationService.calculateOutstanding('Sent', null, null), 'null amount');
    }

    @IsTest
    static void moneyRoundsToTwoDecimals() {
        SmartBillTestDataFactory.assertMoney(10.13, InvoiceCalculationService.money(10.125), 'half-up rounding');
        SmartBillTestDataFactory.assertMoney(0, InvoiceCalculationService.money(null), 'null');
    }

    @IsTest
    static void overdueRules() {
        Date today = Date.today();
        Assert.isTrue(InvoiceCalculationService.isOverdue('Sent', today.addDays(-1), 100, today), 'past due with balance');
        Assert.isFalse(InvoiceCalculationService.isOverdue('Sent', today, 100, today), 'due today is not overdue');
        Assert.isFalse(InvoiceCalculationService.isOverdue('Sent', today.addDays(1), 100, today), 'future due date');
        Assert.isFalse(InvoiceCalculationService.isOverdue('Sent', today.addDays(-5), 0, today), 'no balance');
        Assert.isFalse(InvoiceCalculationService.isOverdue('Paid', today.addDays(-5), 100, today), 'paid status');
        Assert.isFalse(InvoiceCalculationService.isOverdue('Cancelled', today.addDays(-5), 100, today), 'cancelled status');
        Assert.isFalse(InvoiceCalculationService.isOverdue('Sent', null, 100, today), 'missing due date');
    }

    @IsTest
    static void onlySuccessfulPaymentsAreCollected() {
        Account a = SmartBillTestDataFactory.createAccount('Calc Test Co');
        Invoice__c inv = SmartBillTestDataFactory.createInvoice(a.Id, 1000, Date.today().addDays(-10), 'Sent');
        SmartBillTestDataFactory.createPayment(inv.Id, 300, 'Successful');
        SmartBillTestDataFactory.createPayment(inv.Id, 200, 'Successful');
        SmartBillTestDataFactory.createPayment(inv.Id, 400, 'Failed');
        SmartBillTestDataFactory.createPayment(inv.Id, 100, 'Pending');

        Invoice__c loaded = [SELECT Id, Name, Account__c, Account__r.Name, Invoice_Amount__c, Invoice_Date__c,
                                    Due_Date__c, Invoice_Status__c, Description__c FROM Invoice__c WHERE Id = :inv.Id];
        InvoiceCalculationService.InvoiceSnapshot s = InvoiceCalculationService.buildSnapshots(new List<Invoice__c>{ loaded })[0];

        SmartBillTestDataFactory.assertMoney(500, s.collectedAmount, 'collected');
        SmartBillTestDataFactory.assertMoney(500, s.outstandingAmount, 'outstanding');
        Assert.isTrue(s.isOverdue, 'should be overdue');
        Assert.areEqual(10, s.daysOverdue);
        Assert.areEqual('Calc Test Co', s.accountName);
    }

    @IsTest
    static void summarizeExcludesCancelledInvoices() {
        Account a = SmartBillTestDataFactory.createAccount('Totals Co');
        Invoice__c open = SmartBillTestDataFactory.createInvoice(a.Id, 1000, Date.today().addDays(-3), 'Sent');
        Invoice__c cancelled = SmartBillTestDataFactory.createInvoice(a.Id, 9999, Date.today().addDays(-3), 'Cancelled');
        Invoice__c paid = SmartBillTestDataFactory.createInvoice(a.Id, 500, Date.today().addDays(5), 'Sent');
        SmartBillTestDataFactory.createPayment(paid.Id, 500, 'Successful');
        SmartBillTestDataFactory.createPayment(open.Id, 250, 'Successful');

        List<Invoice__c> rows = [SELECT Id, Name, Account__c, Account__r.Name, Invoice_Amount__c, Invoice_Date__c,
                                        Due_Date__c, Invoice_Status__c, Description__c FROM Invoice__c WHERE Account__c = :a.Id];
        InvoiceCalculationService.Totals t = InvoiceCalculationService.summarize(InvoiceCalculationService.buildSnapshots(rows));

        Assert.areEqual(2, t.invoiceCount, 'cancelled excluded');
        Assert.areEqual(1, t.paidCount);
        Assert.areEqual(1, t.overdueCount);
        SmartBillTestDataFactory.assertMoney(1500, t.totalInvoiced, 'invoiced');
        SmartBillTestDataFactory.assertMoney(750, t.totalCollected, 'collected');
        SmartBillTestDataFactory.assertMoney(750, t.totalOutstanding, 'outstanding');
        SmartBillTestDataFactory.assertMoney(750, t.totalOverdueOutstanding, 'overdue outstanding');
        Assert.isNotNull(cancelled.Id);
    }

    @IsTest
    static void emptyInputsAreSafe() {
        Assert.isTrue(InvoiceCalculationService.collectedByInvoice(null).isEmpty());
        Assert.isTrue(InvoiceCalculationService.collectedByInvoice(new Set<Id>()).isEmpty());
        Assert.areEqual(0, InvoiceCalculationService.summarize(new List<InvoiceCalculationService.InvoiceSnapshot>()).invoiceCount);
    }
}
