@IsTest
public class SmartBillTestDataFactory {

    public static Account createAccount(String name) {
        Account a = new Account(Name = name);
        insert a;
        return a;
    }

    public static Invoice__c createInvoice(Id accountId, Decimal amount, Date dueDate, String status) {
        Invoice__c inv = new Invoice__c(
            Account__c = accountId,
            Invoice_Amount__c = amount,
            Invoice_Date__c = Date.today().addDays(-60),
            Due_Date__c = dueDate,
            Invoice_Status__c = status
        );
        insert inv;
        return inv;
    }

    public static Payment__c createPayment(Id invoiceId, Decimal amount, String status) {
        Payment__c p = new Payment__c(
            Invoice__c = invoiceId,
            Payment_Amount__c = amount,
            Payment_Date__c = Date.today(),
            Payment_Method__c = 'Bank Transfer',
            Payment_Status__c = status
        );
        insert p;
        return p;
    }

    public static Invoice__c reload(Id invoiceId) {
        return [SELECT Id, Name, Invoice_Status__c, Invoice_Amount__c FROM Invoice__c WHERE Id = :invoiceId];
    }

    /** Creates a Standard User, optionally with the SmartBill AI Finance User permission set. */
    public static User createUser(String lastName, Boolean withFinancePermissionSet) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String uniq = String.valueOf(Math.abs(Crypto.getRandomLong()));
        User u = new User(
            Alias = 'sb' + uniq.left(5),
            Email = 'sb' + uniq + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = lastName,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            Username = 'sb' + uniq + '@smartbill.test.example.com'
        );
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert u;
            if (withFinancePermissionSet) {
                PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'SmartBill_AI_Finance_User' LIMIT 1];
                insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
            }
        }
        return u;
    }

    public static void assertMoney(Decimal expected, Decimal actual, String message) {
        Assert.isNotNull(actual, message + ' (actual was null)');
        Assert.isTrue((expected - actual).abs() < 0.005, message + ' expected ' + expected + ' but was ' + actual);
    }
}
