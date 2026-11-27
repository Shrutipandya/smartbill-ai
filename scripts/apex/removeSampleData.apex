// Removes only the demo data created by loadSampleData.apex.
String TAG = 'SmartBill AI demo data';
List<Account> oldAccounts = [SELECT Id FROM Account WHERE Description = :TAG];
if (!oldAccounts.isEmpty()) {
    List<Invoice__c> oldInvoices = [SELECT Id FROM Invoice__c WHERE Account__c IN :oldAccounts];
    delete [SELECT Id FROM Payment_Reminder__c WHERE Invoice__c IN :oldInvoices];
    delete [SELECT Id FROM Payment__c WHERE Invoice__c IN :oldInvoices];
    delete oldInvoices;
    delete oldAccounts;
}
System.debug('SmartBill AI demo data removed.');
