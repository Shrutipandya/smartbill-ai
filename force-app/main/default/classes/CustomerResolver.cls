/**
 * Resolves a typed customer name to exactly one accessible Account, or explains why it could not.
 */
public with sharing class CustomerResolver {

    public class Resolution {
        public Account account;
        public String message;
    }

    public static Resolution resolve(String customerName) {
        Resolution r = new Resolution();
        if (String.isBlank(customerName)) {
            r.message = 'Please provide a customer name.';
            return r;
        }
        String trimmed = customerName.trim();
        List<Account> exact = [SELECT Id, Name FROM Account WHERE Name = :trimmed WITH USER_MODE LIMIT 2];
        if (exact.size() == 1) {
            r.account = exact[0];
            return r;
        }
        List<Account> matches = exact;
        if (exact.isEmpty()) {
            String pattern = '%' + SmartBillUtil.escapeLike(trimmed) + '%';
            matches = [SELECT Id, Name FROM Account WHERE Name LIKE :pattern WITH USER_MODE ORDER BY Name LIMIT 6];
        }
        if (matches.isEmpty()) {
            r.message = 'No customer was found matching "' + trimmed + '".';
        } else if (matches.size() == 1) {
            r.account = matches[0];
        } else {
            List<String> names = new List<String>();
            for (Account a : matches) {
                names.add(a.Name);
            }
            r.message = 'Multiple customers match "' + trimmed + '": ' + String.join(names, ', ')
                + '. Please specify which one.';
        }
        return r;
    }
}
