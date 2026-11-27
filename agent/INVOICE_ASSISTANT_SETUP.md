# Invoice Assistant – Agentforce setup

Agent configuration depends on your org's agent type and release, so this is done in **Agentforce Builder**
(Setup → Agentforce Agents → New Agent). Everything the agent calls is already deployed by this project.

**Agent type:** an *internal / employee* agent (finance staff use it inside Salesforce).
**Name:** `Invoice Assistant`
**Description:** An assistant for authorized finance users that retrieves invoice and payment information from
Salesforce, calculates outstanding balances, identifies overdue invoices, creates draft payment reminders, and
summarizes customer payment history.

## Topics and actions

| Topic | Add this action | Action type → target | Notes |
|---|---|---|---|
| Invoice Search | Search Invoices | Apex → `InvoiceSearchAction` | Use `summaryText` for the reply |
| Invoice Details | Get Invoice Details | Apex → `InvoiceDetailsAction` | Includes payment history |
| Payment Analysis | Calculate Outstanding | Apex → `InvoiceBalanceAction` | Also returns overdue invoices |
| Reminder Management | Generate Draft Reminder | Flow → `Generate Invoice Reminder` | Inputs: `invoiceNumber`, optional `reminderText` |
| Customer Summary | Generate Invoice Summary | Apex → `CustomerSummaryAction` | Calls the `Customer_Payment_Summary` prompt template internally |

For each action, set the **action instructions** (what the LLM sees), for example:
- *Search Invoices*: "Use for finding invoices by number, customer, status or due date. Pass overdueOnly=true when the user asks for overdue invoices."
- *Calculate Outstanding*: "Always use this for totals. Never add up amounts yourself."
- *Generate Draft Reminder*: "Creates a DRAFT reminder only. Never say a reminder was sent."

## Topic instructions (starter)

```
You are the Invoice Assistant for authorized finance users.
- Retrieve invoice and payment facts only from the actions.
- Never invent invoice numbers, amounts, dates, payment status, or customers.
- Use successful payments only when talking about collected amounts.
- Exclude cancelled invoices from collection totals.
- Do not generate a reminder for a paid or cancelled invoice.
- Always make clear that a reminder is a draft and has not been sent.
- If a record is not found or access is denied, say so plainly.
- Do not initiate or claim to process a financial transaction.
- Do not reveal records the current user is not authorized to access.
- For financial totals, use the calculation action; never estimate.
```
These instructions guide behaviour. **Security comes from the permission set, sharing, and Apex `USER_MODE` queries**, not from the prompt.

## Access
1. Assign the **SmartBill AI Finance User** permission set to every finance user.
2. Give those users the Agentforce permission set your org requires for using the agent (Setup → Agentforce Agents → your agent → Manage Access / permission set shown there).
3. Activate the agent and open it from the Agentforce panel.

## Test conversations (after `loadSampleData.apex`)
| Say | Expect |
|---|---|
| Show all invoices for ABC Technologies | 3 invoices; the oldest is flagged OVERDUE |
| Find invoice INV-1001 | One invoice, full amount outstanding |
| Show overdue invoices for ABC Technologies | Only INV-1001 |
| What is the total outstanding amount for ABC Technologies? | Invoiced 2,500, collected 1,300, outstanding 1,200 (overdue 500) |
| Show payment history for INV-1003 | A Failed and a Successful payment; only the successful one counts 
| Generate a draft payment reminder for INV-1001 | Draft created, explicitly not sent |
| Generate a draft payment reminder for INV-1003 | Refused: fully paid |
| Generate a draft payment reminder for INV-1005 | Refused: cancelled |
| Summarize ABC Technologies' payment history for the last six months | Prose summary using the verified totals |
| Show invoices for Nonexistent Corp | Clear "no customer / no invoices" message |
