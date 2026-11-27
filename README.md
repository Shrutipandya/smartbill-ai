# SmartBill AI – Agentforce-Powered Invoice Management

A Salesforce DX project implementing the SmartBill AI design: a custom invoice data model, deterministic Apex
services, an Agentforce-ready action layer, a controlled reminder Flow, a Prompt Builder summary, and an LWC dashboard.

**Principle:** Apex calculates, Flow orchestrates, Prompt Builder describes, Agentforce converses.
Security is enforced in metadata and `USER_MODE` queries, never in agent instructions.

## What is in the box

| Area | Contents |
|---|---|
| Data model | `Invoice__c`, `Payment__c`, `Payment_Reminder__c` (fields, lookups, validation rules, layouts, list views), tabs, **SmartBill AI** Lightning app |
| Apex services | `InvoiceCalculationService` (single source of truth for balances), `InvoiceSearchService`, `InvoiceDetailsService`, `CustomerResolver`, `CustomerSummaryService` |
| Agent actions | `InvoiceSearchAction`, `InvoiceDetailsAction`, `InvoiceBalanceAction`, `ReminderEligibilityAction`, `CustomerSummaryAction` |
| Trigger | `PaymentTrigger` blocks overpayment and keeps Paid / Partially Paid status in sync |
| Flow | `Generate_Invoice_Reminder` – validates, prevents duplicate drafts, creates **Draft** reminders only |
| LWC | `invoiceDashboard` (KPI cards, searchable/filterable invoice table, recent payments, assistant hint) on the `SmartBill Dashboard` app page |
| Security | `SmartBill_AI_Finance_User` permission set (least privilege, OWD = Public Read Only with object access gated by the permission set) |
| Tests | 7 test classes covering calculations, boundaries, trigger, search, bulk, flow, security (finance user vs no-access user), dashboard |
| Extras | `scripts/apex/` sample data, `prompt-templates/`, `agent/INVOICE_ASSISTANT_SETUP.md` |

## 1. Prerequisites
Agentforce Developer Edition org (free) · Salesforce CLI (`sf`) · VS Code + Salesforce Extension Pack · Git.

```bash
sf org login web --alias smartbill --set-default
```

## 2. Deploy
```bash
sf project deploy start --source-dir force-app --target-org smartbill
sf org assign permset --name SmartBill_AI_Finance_User --target-org smartbill
sf apex run --file scripts/apex/loadSampleData.apex --target-org smartbill
sf apex run test --test-level RunLocalTests --result-format human --wait 10 --target-org smartbill
```
Open **App Launcher → SmartBill AI**.

## 3. How the rules are implemented
- **Outstanding** = Invoice Amount − SUM(`Successful` payments). Failed/Pending never count; Cancelled invoices are zero and excluded from totals; overpayment never yields a negative balance.
- **Overdue** = not Cancelled/Paid AND Due Date < today AND Outstanding > 0. It is derived at read time (the `Overdue` picklist value is kept for compatibility but is not set automatically).
- **Paid / Partially Paid** are maintained by `PaymentTrigger` from payment records; `Cancelled` and `Draft` are never overwritten.
- **Reminders** are always created as `Draft`. Nothing in this project sends email.
- **Bulk safety:** details, eligibility and status maintenance use a fixed number of queries for any number of records. Search and balance actions run per request (their criteria differ), capped at 20 requests per call.

## 4. Manual steps (cannot be deployed reliably as metadata)
1. **Prompt template:** Setup → Prompt Builder → New Prompt Template → type *Flex*, name `Customer_Payment_Summary`
   (API name must match exactly). Add three *Free Text* inputs: `customerName`, `reportingPeriod`, `verifiedFacts`.
   Paste the text from `prompt-templates/Customer_Payment_Summary.prompt.txt`, then Activate.
   (A best-effort metadata version is included in that folder if you prefer to deploy it.)
2. **Agent:** follow `agent/INVOICE_ASSISTANT_SETUP.md` (topics, actions, instructions, test script).
3. **Users:** assign the permission set to finance users, plus whatever Agentforce access permission your org requires.

## 5. Demo script
Dashboard KPIs → ask for ABC Technologies' invoices → outstanding balance (Apex did the math) → payment history of INV-1003
(a failed attempt is shown but not counted) → draft reminder for INV-1001 (open the created `Payment_Reminder__c`) →
customer summary (Prompt Builder on verified facts) → negative case: reminder for paid INV-1003 or cancelled INV-1005 is refused.
*Invoice numbers continue incrementing if you reload sample data, so the INV-100x names in the script apply to the first load.*

## 6. Honest notes and known limits
- This project was generated and statically checked (XML well-formedness, bracket balance, metadata/permission consistency) but **not compiled or deployed** in a live org from here. Run the deploy and tests in step 2 first; if the CLI reports an error, send it to me and I will fix it.
- Dashboard metrics cover the first 500 invoices the user can access (ordered by due date); the table shows 100. Larger volumes need aggregate-based KPIs or reports.
- The "Open assistant" button is a hint card rather than a launcher, because there is no stable generic API to open the Agentforce panel from an LWC across org types.
- Tab icons use a single stock icon (`Custom70: Handsaw`); change them under Setup → Tabs.
- OWD is *Public Read Only* on the custom objects; access is gated by the permission set. For stricter, owner/role-based finance access, switch to Private and add sharing rules, and extend the sample data owner accordingly.
- Not a substitute for an accounting system or production payment processing (see design Appendix B).
