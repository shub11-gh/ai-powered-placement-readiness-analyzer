import { LightningElement, api } from 'lwc';
import { peek, remember } from 'c/dataCache';
import getPlan from '@salesforce/apex/ActionPlanService.getPlan';
import refreshPlan from '@salesforce/apex/ActionPlanService.refreshPlan';
import updateStatus from '@salesforce/apex/ActionPlanService.updateStatus';

const FILTERS = [
    { value: 'all', label: 'All tasks' },
    { value: 'todo', label: 'To do' },
    { value: 'progress', label: 'In progress' },
    { value: 'done', label: 'Done' }
];
const STATUS_OF = { todo: 'Pending', progress: 'In Progress', done: 'Completed' };
const COMPACT_ROWS = 3;

export default class StudentActionPlan extends LightningElement {
    // Set on a Student Profile record page; studentId is passed by the portal and the dashboard.
    @api recordId;
    @api studentId;
    // Compact: the dashboard's "My tasks" card (three tasks and a link to the full plan).
    @api compact = false;

    plan;
    errorMessage = '';
    filter = 'all';
    // idle | loading | saving
    state = 'loading';

    connectedCallback() {
        this.load();
    }

    get targetId() {
        return this.recordId || this.studentId || null;
    }

    // Nothing to show yet (first load, or building a plan that has no tasks): placeholder rows.
    // Tasks already on screen: they stay, and the refresh arrow turns.
    get showSkeleton() { return this.isBusy && !this.hasItems; }
    get showSpinner() { return this.isBusy && this.hasItems; }
    get refreshClass() { return this.showSpinner ? 'pr-circ spinning' : 'pr-circ'; }

    get isBusy() {
        return this.state !== 'idle';
    }

    get isFull() {
        return !this.compact;
    }

    get title() {
        return this.compact ? 'My tasks' : 'Action plan';
    }

    get subtitle() {
        return this.compact
            ? 'Your 4-week action plan'
            : 'Eight tasks over four weeks, picked for your weakest areas. Tick a task when you finish it.';
    }

    get filters() {
        return FILTERS.map((f) => ({ ...f, className: 'pr-chip' + (f.value === this.filter ? ' on' : '') }));
    }

    get allItems() {
        return (this.plan?.items || []).map((item) => ({
            ...item,
            isDone: item.status === 'Completed',
            canStart: item.status === 'Pending',
            rowClass: 'task' + (item.status === 'Completed' ? ' done' : ''),
            statusLabel: item.status === 'Completed' ? 'Done' : this.isOverdue(item) ? 'Overdue' : item.status === 'In Progress' ? 'In progress' : 'To do',
            statusClass: 'pr-pill ' + (item.status === 'Completed' ? 'lime' : this.isOverdue(item) ? 'orange' : item.status === 'In Progress' ? 'sky' : ''),
            meta: [item.area, item.week ? `Week ${item.week}` : null, item.resourceType, item.minutes ? `${item.minutes} min` : null,
                item.dueDate ? 'Due ' + new Date(item.dueDate + 'T00:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'short' }) : null]
                .filter(Boolean).join(' · ')
        }));
    }

    isOverdue(item) {
        return item.status !== 'Completed' && Boolean(item.dueDate) && new Date(item.dueDate + 'T23:59:59') < new Date();
    }

    get visibleItems() {
        const wanted = STATUS_OF[this.filter];
        const items = this.allItems.filter((i) => !wanted || i.status === wanted);
        return this.compact ? items.slice(0, COMPACT_ROWS) : items;
    }

    get weeks() {
        const byWeek = new Map();
        this.visibleItems.forEach((item) => {
            const week = item.week || 0;
            if (!byWeek.has(week)) {
                byWeek.set(week, []);
            }
            byWeek.get(week).push(item);
        });
        return [...byWeek.entries()].sort((a, b) => a[0] - b[0])
            .map(([week, items]) => ({ week, label: week ? `Week ${week}` : 'Other', items }));
    }

    get hasItems() {
        return (this.plan?.items || []).length > 0;
    }

    get hasVisible() {
        return this.visibleItems.length > 0;
    }

    get showFilteredEmpty() {
        return this.hasItems && !this.hasVisible;
    }

    get showEmpty() {
        return this.state === 'idle' && !this.hasItems && !this.errorMessage;
    }

    get progressLabel() {
        return `${this.plan?.completed || 0} of ${this.plan?.total || 0} done`;
    }

    get progressStyle() {
        return `width:${this.plan?.percentComplete || 0}%`;
    }

    async load() {
        const key = 'actionPlan:' + (this.targetId || 'me');
        if (!this.plan) {
            this.plan = peek(key);
        }
        this.state = this.plan ? 'idle' : 'loading';
        this.errorMessage = '';
        try {
            this.plan = await getPlan({ studentId: this.targetId });
            remember(key, this.plan);
        } catch (error) {
            this.errorMessage = this.reduceError(error);
        } finally {
            this.state = 'idle';
        }
    }

    handleFilter(event) {
        this.filter = event.currentTarget.dataset.value;
    }

    handleViewAll() {
        this.dispatchEvent(new CustomEvent('navigate', { detail: { page: 'actions' } }));
    }

    async handleRefresh() {
        this.state = 'saving';
        this.errorMessage = '';
        try {
            this.plan = await refreshPlan({ studentId: this.targetId });
        } catch (error) {
            this.errorMessage = this.reduceError(error);
        } finally {
            this.state = 'idle';
        }
    }

    async handleToggle(event) {
        await this.setStatus(event.target.dataset.id, event.target.checked ? 'Completed' : 'Pending');
    }

    async handleStart(event) {
        await this.setStatus(event.currentTarget.dataset.id, 'In Progress');
    }

    async setStatus(itemId, status) {
        this.state = 'saving';
        this.errorMessage = '';
        try {
            this.plan = await updateStatus({ itemId, status });
        } catch (error) {
            this.errorMessage = this.reduceError(error);
        } finally {
            this.state = 'idle';
        }
    }

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        return error?.body?.message || error?.message || 'Something went wrong.';
    }
}
