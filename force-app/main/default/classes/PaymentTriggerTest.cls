@IsTest
private class PaymentTriggerTest {

    @IsTest
    static void overpaymentIsBlocked() {
        Account a = SmartBillTestDataFactory.createAccount('Trigger Co');
        Invoice__c inv = SmartBillTestDataFactory.createInvoice(a.Id, 1000, Date.today().addDays(10), 'Sent');
        SmartBillTestDataFactory.createPayment(inv.Id, 800, 'Successful');

        Payment__c tooMuch = new Payment__c(Invoice__c = inv.Id, Payment_Amount__c = 300, Payment_Status__c = 'Successful');
        Database.SaveResult sr = Database.insert(tooMuch, false);
        Assert.isFalse(sr.isSuccess(), 'overpayment must be rejected');
        Assert.isTrue(sr.getErrors()[0].getMessage().contains('cannot exceed'));
    }

    @IsTest
    static void failedAndPendingPaymentsAreNotChecked() {
        Account a = SmartBillTestDataFactory.createAccount('Trigger Co 2');
        Invoice__c inv = SmartBillTestDataFactory.createInvoice(a.Id, 1000, Date.today().addDays(10), 'Sent');
        Payment__c failed = new Payment__c(Invoice__c = inv.Id, Payment_Amount__c = 5000, Payment_Status__c = 'Failed');
        Assert.isTrue(Database.insert(failed, false).isSuccess(), 'failed payments do not count');
        Assert.areEqual('Sent', SmartBillTestDataFactory.reload(inv.Id).Invoice_Status__c);
    }

    @IsTest
    static void statusFollowsSuccessfulPayments() {
        Account a = SmartBillTestDataFactory.createAccount('Status Co');
        Invoice__c inv = SmartBillTestDataFactory.createInvoice(a.Id, 1000, Date.today().addDays(10), 'Sent');

        Payment__c first = SmartBillTestDataFactory.createPayment(inv.Id, 400, 'Successful');
        Assert.areEqual('Partially Paid', SmartBillTestDataFactory.reload(inv.Id).Invoice_Status__c);

        Payment__c second = SmartBillTestDataFactory.createPayment(inv.Id, 600, 'Successful');
        Assert.areEqual('Paid', SmartBillTestDataFactory.reload(inv.Id).Invoice_Status__c);

        delete second;
        Assert.areEqual('Partially Paid', SmartBillTestDataFactory.reload(inv.Id).Invoice_Status__c);

        delete first;
        Assert.areEqual('Sent', SmartBillTestDataFactory.reload(inv.Id).Invoice_Status__c);
    }

    @IsTest
    static void cancelledAndDraftInvoicesKeepTheirStatus() {
        Account a = SmartBillTestDataFactory.createAccount('Keep Co');
        Invoice__c cancelled = SmartBillTestDataFactory.createInvoice(a.Id, 1000, Date.today().addDays(10), 'Cancelled');
        Invoice__c draft = SmartBillTestDataFactory.createInvoice(a.Id, 1000, Date.today().addDays(10), 'Draft');
        SmartBillTestDataFactory.createPayment(cancelled.Id, 100, 'Successful');
        SmartBillTestDataFactory.createPayment(draft.Id, 100, 'Successful');
        Assert.areEqual('Cancelled', SmartBillTestDataFactory.reload(cancelled.Id).Invoice_Status__c);
        Assert.areEqual('Draft', SmartBillTestDataFactory.reload(draft.Id).Invoice_Status__c);
    }

    @IsTest
    static void bulkInsertAcrossInvoices() {
        Account a = SmartBillTestDataFactory.createAccount('Bulk Co');
        List<Invoice__c> invoices = new List<Invoice__c>();
        for (Integer i = 0; i < 5; i++) {
            invoices.add(new Invoice__c(Account__c = a.Id, Invoice_Amount__c = 1000, Invoice_Date__c = Date.today().addDays(-5),
                Due_Date__c = Date.today().addDays(5), Invoice_Status__c = 'Sent'));
        }
        insert invoices;
        List<Payment__c> payments = new List<Payment__c>();
        for (Invoice__c inv : invoices) {
            for (Integer j = 0; j < 10; j++) {
                payments.add(new Payment__c(Invoice__c = inv.Id, Payment_Amount__c = 100, Payment_Status__c = 'Successful'));
            }
        }
        insert payments;
        for (Invoice__c inv : [SELECT Invoice_Status__c FROM Invoice__c WHERE Account__c = :a.Id]) {
            Assert.areEqual('Paid', inv.Invoice_Status__c);
        }
    }
}
