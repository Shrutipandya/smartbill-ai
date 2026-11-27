import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getDashboardData from '@salesforce/apex/InvoiceDashboardController.getDashboardData';

const INVOICE_COLUMNS = [
    {
        label: 'Invoice',
        fieldName: 'invoiceUrl',
        type: 'url',
        typeAttributes: { label: { fieldName: 'invoiceNumber' }, target: '_self' }
    },
    { label: 'Customer', fieldName: 'customerName' },
    { label: 'Invoice Amount', fieldName: 'invoiceAmount', type: 'currency', cellAttributes: { alignment: 'left' } },
    { label: 'Collected', fieldName: 'collectedAmount', type: 'currency', cellAttributes: { alignment: 'left' } },
    { label: 'Outstanding', fieldName: 'outstandingAmount', type: 'currency', cellAttributes: { alignment: 'left' } },
    { label: 'Due Date', fieldName: 'dueDate', type: 'date-local' },
    { label: 'Status', fieldName: 'displayStatus', cellAttributes: { class: { fieldName: 'statusClass' } } }
];

const PAYMENT_COLUMNS = [
    { label: 'Payment', fieldName: 'paymentNumber' },
    { label: 'Invoice', fieldName: 'invoiceNumber' },
    { label: 'Amount', fieldName: 'amount', type: 'currency', cellAttributes: { alignment: 'left' } },
    { label: 'Payment Date', fieldName: 'paymentDate', type: 'date-local' },
    { label: 'Method', fieldName: 'method' }
];

const FILTER_OPTIONS = [
    { label: 'All invoices', value: 'All' },
    { label: 'Overdue', value: 'Overdue' },
    { label: 'Open balance', value: 'Open' },
    { label: 'Paid', value: 'Paid' },
    { label: 'Cancelled', value: 'Cancelled' }
];

function reduceError(error) {
    if (!error) {
        return 'Unknown error';
    }
    if (error.body && typeof error.body.message === 'string') {
        return error.body.message;
    }
    if (typeof error.message === 'string') {
        return error.message;
    }
    return 'The dashboard could not be loaded.';
}

export default class InvoiceDashboard extends LightningElement {
    invoiceColumns = INVOICE_COLUMNS;
    paymentColumns = PAYMENT_COLUMNS;
    filterOptions = FILTER_OPTIONS;

    data;
    errorMessage;
    isLoading = true;
    searchTerm = '';
    statusFilter = 'All';
    wiredResult;

    @wire(getDashboardData)
    wiredDashboard(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.data = data;
            this.errorMessage = undefined;
            this.isLoading = false;
        } else if (error) {
            this.data = undefined;
            this.errorMessage = reduceError(error);
            this.isLoading = false;
        }
    }

    get currencyCode() {
        return this.data ? this.data.currencyCode : undefined;
    }

    get kpiCards() {
        if (!this.data) {
            return [];
        }
        const k = this.data.kpis;
        return [
            { key: 'count', label: 'Invoices', value: k.invoiceCount, isCurrency: false, valueClass: 'kpi-value' },
            { key: 'invoiced', label: 'Total invoiced', value: k.totalInvoiced, isCurrency: true, valueClass: 'kpi-value' },
            { key: 'collected', label: 'Total collected', value: k.totalCollected, isCurrency: true, valueClass: 'kpi-value' },
            { key: 'outstanding', label: 'Total outstanding', value: k.totalOutstanding, isCurrency: true, valueClass: 'kpi-value' },
            {
                key: 'overdue',
                label: 'Overdue invoices',
                value: k.overdueCount,
                isCurrency: false,
                valueClass: k.overdueCount > 0 ? 'kpi-value kpi-value-alert' : 'kpi-value'
            }
        ];
    }

    get filteredInvoices() {
        if (!this.data) {
            return [];
        }
        const term = this.searchTerm.trim().toLowerCase();
        return this.data.invoices
            .filter((row) => {
                switch (this.statusFilter) {
                    case 'Overdue':
                        return row.isOverdue;
                    case 'Open':
                        return row.status !== 'Cancelled' && row.outstandingAmount > 0;
                    case 'Paid':
                        return row.status === 'Paid';
                    case 'Cancelled':
                        return row.status === 'Cancelled';
                    default:
                        return true;
                }
            })
            .filter(
                (row) =>
                    !term ||
                    (row.invoiceNumber && row.invoiceNumber.toLowerCase().includes(term)) ||
                    (row.customerName && row.customerName.toLowerCase().includes(term))
            )
            .map((row) => ({
                ...row,
                invoiceUrl: `/lightning/r/Invoice__c/${row.id}/view`,
                statusClass: row.isOverdue ? 'slds-text-color_error' : ''
            }));
    }

    get hasInvoices() {
        return this.filteredInvoices.length > 0;
    }

    get hasPayments() {
        return this.data && this.data.recentPayments.length > 0;
    }

    handleSearch(event) {
        this.searchTerm = event.target.value || '';
    }

    handleFilter(event) {
        this.statusFilter = event.detail.value;
    }

    async handleRefresh() {
        this.isLoading = true;
        try {
            await refreshApex(this.wiredResult);
        } finally {
            this.isLoading = false;
        }
    }
}
