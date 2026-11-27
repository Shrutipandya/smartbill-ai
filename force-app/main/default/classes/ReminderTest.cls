@IsTest
private class ReminderTest {

    private static Map<String, Invoice__c> seed() {
        Account a = SmartBillTestDataFactory.createAccount('Reminder Co');
        Map<String, Invoice__c> m = new Map<String, Invoice__c>();
        m.put('open', SmartBillTestDataFactory.createInvoice(a.Id, 500, Date.today().addDays(-5), 'Sent'));
        m.put('paid', SmartBillTestDataFactory.createInvoice(a.Id, 300, Date.today().addDays(5), 'Sent'));
        m.put('cancelled', SmartBillTestDataFactory.createInvoice(a.Id, 900, Date.today().addDays(5), 'Cancelled'));
        SmartBillTestDataFactory.createPayment(m.get('paid').Id, 300, 'Successful');
        Map<Id, Invoice__c> byId = new Map<Id, Invoice__c>([SELECT Id, Name FROM Invoice__c]);
        for (String k : new List<String>(m.keySet())) {
            m.put(k, byId.get(m.get(k).Id));
        }
        return m;
    }

    private static ReminderEligibilityAction.Response check(String invoiceNumber) {
        ReminderEligibilityAction.Request req = new ReminderEligibilityAction.Request();
        req.invoiceNumber = invoiceNumber;
        return ReminderEligibilityAction.check(new List<ReminderEligibilityAction.Request>{ req })[0];
    }

    @IsTest
    static void eligibilityRules() {
        Map<String, Invoice__c> m = seed();

        ReminderEligibilityAction.Response open = check(m.get('open').Name);
        Assert.isTrue(open.eligible, open.message);
        SmartBillTestDataFactory.assertMoney(500, open.outstandingAmount, 'outstanding');
        Assert.isTrue(open.defaultMessage.contains('overdue by 5'));

        Assert.isFalse(check(m.get('paid').Name).eligible, 'paid invoice');
        Assert.isFalse(check(m.get('cancelled').Name).eligible, 'cancelled invoice');
        ReminderEligibilityAction.Response unknown = check('INV-000000');
        Assert.isFalse(unknown.found);
        Assert.isFalse(unknown.eligible);
        Assert.isFalse(check(null).eligible);
    }

    @IsTest
    static void flowCreatesExactlyOneDraftAndBlocksDuplicates() {
        Map<String, Invoice__c> m = seed();
        String num = m.get('open').Name;

        Flow.Interview first = Flow.Interview.createInterview('Generate_Invoice_Reminder', new Map<String, Object>{ 'invoiceNumber' => num });
        first.start();
        Assert.areEqual(true, (Boolean) first.getVariableValue('success'), (String) first.getVariableValue('message'));
        Assert.isNotNull(first.getVariableValue('reminderId'));

        List<Payment_Reminder__c> reminders = [SELECT Reminder_Status__c, Reminder_Message__c, Account__c FROM Payment_Reminder__c];
        Assert.areEqual(1, reminders.size());
        Assert.areEqual('Draft', reminders[0].Reminder_Status__c, 'never created as Sent');
        Assert.isTrue(reminders[0].Reminder_Message__c.contains(num));
        Assert.isNotNull(reminders[0].Account__c);

        Flow.Interview second = Flow.Interview.createInterview('Generate_Invoice_Reminder', new Map<String, Object>{ 'invoiceNumber' => num });
        second.start();
        Assert.areEqual(false, (Boolean) second.getVariableValue('success'));
        Assert.isTrue(((String) second.getVariableValue('message')).contains('already exists'));
        Assert.areEqual(1, [SELECT COUNT() FROM Payment_Reminder__c], 'no duplicate draft');
    }

    @IsTest
    static void flowUsesCustomReminderText() {
        Map<String, Invoice__c> m = seed();
        Flow.Interview f = Flow.Interview.createInterview('Generate_Invoice_Reminder',
            new Map<String, Object>{ 'invoiceNumber' => m.get('open').Name, 'reminderText' => 'Custom text' });
        f.start();
        Assert.areEqual('Custom text', [SELECT Reminder_Message__c FROM Payment_Reminder__c LIMIT 1].Reminder_Message__c);
    }

    @IsTest
    static void flowRejectsPaidCancelledAndUnknownInvoices() {
        Map<String, Invoice__c> m = seed();
        for (String num : new List<String>{ m.get('paid').Name, m.get('cancelled').Name, 'INV-000000' }) {
            Flow.Interview f = Flow.Interview.createInterview('Generate_Invoice_Reminder', new Map<String, Object>{ 'invoiceNumber' => num });
            f.start();
            Assert.areEqual(false, (Boolean) f.getVariableValue('success'), num);
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Payment_Reminder__c]);
    }
}
