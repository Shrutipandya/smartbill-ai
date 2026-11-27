// SmartBill AI demo data (synthetic). Safe to re-run: it removes only records it created
// (Accounts tagged with the Description below) before inserting fresh ones.
// Run:  sf apex run --file scripts/apex/loadSampleData.apex --target-org <alias>
String TAG = 'SmartBill AI demo data';
List<Account> accounts = [SELECT Id, Name, Description FROM Account];
List<Account> oldAccounts = new List<Account>();
for (Account acc : accounts) {
    if (acc.Description != null && acc.Description.contains(TAG)) {
        oldAccounts.add(acc);
    }
}
// ---- cleanup of previous demo data (children first) ----
if (!oldAccounts.isEmpty()) {
    List<Invoice__c> oldInvoices = [SELECT Id FROM Invoice__c WHERE Account__c IN :oldAccounts];
    delete [SELECT Id FROM Payment_Reminder__c WHERE Invoice__c IN :oldInvoices];
    delete [SELECT Id FROM Payment__c WHERE Invoice__c IN :oldInvoices];
    delete oldInvoices;
    delete oldAccounts;
}

// ---- accounts ----
Account abc  = new Account(Name = 'ABC Technologies', Description = TAG);
Account xyz  = new Account(Name = 'XYZ Solutions',    Description = TAG);
Account glob = new Account(Name = 'Global Infotech',  Description = TAG);
insert new List<Account>{ abc, xyz, glob };

// ---- invoices (dates are relative so the demo stays meaningful on any day) ----
Date t = Date.today();
List<Invoice__c> inv = new List<Invoice__c>{
    new Invoice__c(Account__c = abc.Id,  Invoice_Amount__c = 500,  Invoice_Date__c = t.addDays(-45), Due_Date__c = t.addDays(-16), Invoice_Status__c = 'Sent',      Description__c = 'Consulting retainer - overdue, nothing paid'),
    new Invoice__c(Account__c = abc.Id,  Invoice_Amount__c = 1200, Invoice_Date__c = t.addDays(-20), Due_Date__c = t.addDays(2),   Invoice_Status__c = 'Sent',      Description__c = 'Implementation services - partially paid'),
    new Invoice__c(Account__c = abc.Id,  Invoice_Amount__c = 800,  Invoice_Date__c = t.addDays(-10), Due_Date__c = t.addDays(9),   Invoice_Status__c = 'Sent',      Description__c = 'Support plan - fully paid (one failed attempt first)'),
    new Invoice__c(Account__c = xyz.Id,  Invoice_Amount__c = 2000, Invoice_Date__c = t.addDays(-5),  Due_Date__c = t.addDays(19),  Invoice_Status__c = 'Sent',      Description__c = 'Platform license - pending payment does not count'),
    new Invoice__c(Account__c = glob.Id, Invoice_Amount__c = 1500, Invoice_Date__c = t.addDays(-40), Due_Date__c = t.addDays(-10), Invoice_Status__c = 'Cancelled', Description__c = 'Cancelled engagement - excluded from totals'),
    new Invoice__c(Account__c = glob.Id, Invoice_Amount__c = 3000, Invoice_Date__c = t.addDays(-60), Due_Date__c = t.addDays(-30), Invoice_Status__c = 'Sent',      Description__c = 'Data migration - overdue, partially paid')
};
insert inv;

// ---- payments (the PaymentTrigger sets Paid / Partially Paid automatically) ----
insert new List<Payment__c>{
    new Payment__c(Invoice__c = inv[1].Id, Payment_Amount__c = 500,  Payment_Date__c = t.addDays(-12), Payment_Method__c = 'Bank Transfer', Payment_Status__c = 'Successful', Transaction_Reference__c = 'TXN-DEMO-001'),
    new Payment__c(Invoice__c = inv[2].Id, Payment_Amount__c = 800,  Payment_Date__c = t.addDays(-9),  Payment_Method__c = 'UPI',           Payment_Status__c = 'Failed',     Transaction_Reference__c = 'TXN-DEMO-002'),
    new Payment__c(Invoice__c = inv[2].Id, Payment_Amount__c = 800,  Payment_Date__c = t.addDays(-8),  Payment_Method__c = 'Credit Card',   Payment_Status__c = 'Successful', Transaction_Reference__c = 'TXN-DEMO-003'),
    new Payment__c(Invoice__c = inv[3].Id, Payment_Amount__c = 2000, Payment_Date__c = t.addDays(-1),  Payment_Method__c = 'Bank Transfer', Payment_Status__c = 'Pending',    Transaction_Reference__c = 'TXN-DEMO-004'),
    new Payment__c(Invoice__c = inv[5].Id, Payment_Amount__c = 1000, Payment_Date__c = t.addDays(-25), Payment_Method__c = 'Bank Transfer', Payment_Status__c = 'Successful', Transaction_Reference__c = 'TXN-DEMO-005'),
    new Payment__c(Invoice__c = inv[5].Id, Payment_Amount__c = 500,  Payment_Date__c = t.addDays(-15), Payment_Method__c = 'Cash',          Payment_Status__c = 'Successful', Transaction_Reference__c = 'TXN-DEMO-006')
};

System.debug('SmartBill AI demo data loaded: ' + [SELECT COUNT() FROM Invoice__c WHERE Account__c IN (:abc.Id, :xyz.Id, :glob.Id)] + ' invoices.');
