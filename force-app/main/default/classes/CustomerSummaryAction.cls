/**
 * Agentforce action: Generate Invoice Summary. Apex gathers and calculates the facts, then the
 * Customer_Payment_Summary prompt template turns them into a readable summary. If the template
 * cannot run, the verified facts are still returned.
 */
public with sharing class CustomerSummaryAction {

    public class Request {
        @InvocableVariable(label='Customer Name' required=true)
        public String customerName;
        @InvocableVariable(label='Months Back' description='Reporting period in months ending today. Default 6, maximum 36.')
        public Integer monthsBack;
    }

    public class Response {
        @InvocableVariable public Boolean success;
        @InvocableVariable public String message;
        @InvocableVariable public String customerName;
        @InvocableVariable public String reportingPeriod;
        @InvocableVariable(description='AI-written summary of the verified facts. Empty if the template could not run.')
        public String summary;
        @InvocableVariable(description='Verified calculated facts the summary is based on.')
        public String verifiedFacts;
    }

    @InvocableMethod(
        label='Generate Invoice Summary'
        description='Summarizes a customer payment history for a period using verified Salesforce data and a prompt template.'
        category='SmartBill AI'
    )
    public static List<Response> summarize(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null) {
            return responses;
        }
        for (Request req : requests) {
            responses.add(run(req));
        }
        return responses;
    }

    private static Response run(Request req) {
        Response r = new Response();
        r.success = false;
        try {
            CustomerResolver.Resolution res = CustomerResolver.resolve(req == null ? null : req.customerName);
            if (res.account == null) {
                r.message = res.message;
                return r;
            }
            Integer months = (req.monthsBack == null || req.monthsBack < 1) ? 6 : Math.min(req.monthsBack, 36);
            Date endDate = Date.today();
            Date startDate = endDate.addMonths(-months);
            r.customerName = res.account.Name;
            r.reportingPeriod = startDate + ' to ' + endDate;
            r.verifiedFacts = CustomerSummaryService.buildFacts(res.account, startDate, endDate);
            r.success = true;
            try {
                r.summary = CustomerSummaryService.generate(r.customerName, r.reportingPeriod, r.verifiedFacts);
                r.message = String.isBlank(r.summary)
                    ? 'The summary template returned no text. Verified facts are included.'
                    : 'Summary generated from verified Salesforce data.';
            } catch (Exception genError) {
                r.message = 'The AI summary is unavailable right now. Verified facts are included.';
            }
        } catch (Exception e) {
            r.success = false;
            r.message = SmartBillUtil.safeMessage(e);
        }
        return r;
    }
}
