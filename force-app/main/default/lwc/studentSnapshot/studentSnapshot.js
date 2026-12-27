import { LightningElement, api } from 'lwc';
import { peek, remember } from 'c/dataCache';
import { NavigationMixin } from 'lightning/navigation';
import getStudentSnapshot from '@salesforce/apex/PortalController.getStudentSnapshot';
import resetSetup from '@salesforce/apex/SetupWizardController.resetSetup';

const BAND_PILLS = { Ready: 'lime', 'Almost Ready': 'sky', Developing: 'orange', 'At Risk': 'orange', Foundation: 'teal' };
const PLAN_PILLS = { Approved: 'lime', 'Changes Requested': 'orange', 'Waiting for mentor review': 'sky' };
const TILE_COLOURS = ['orange', 'violet', 'pink'];

/**
 * A short, read-only view of one student for mentors and coordinators: the score, the six
 * areas, the three biggest gaps and progress counts. Deliberately leaves out contact
 * details, evidence and the AI text, which stay on the full record.
 */
export default class StudentSnapshot extends NavigationMixin(LightningElement) {
    snap;
    errorMessage = '';
    _studentId;
    // Coordinators only (the server checks too): send the student through first-login setup again.
    @api canResetSetup = false;
    confirmingReset = false;
    resetting = false;
    resetMessage = '';

    @api
    get studentId() {
        return this._studentId;
    }
    set studentId(value) {
        this._studentId = value;
        this.load();
    }

    async load() {
        if (!this._studentId) {
            return;
        }
        const key = 'snapshot:' + this._studentId;
        this.snap = peek(key);
        this.errorMessage = '';
        this.confirmingReset = false;
        try {
            this.snap = await getStudentSnapshot({ studentId: this._studentId });
            remember(key, this.snap);
        } catch (error) {
            this.errorMessage = error?.body?.message || 'This student could not be loaded.';
        }
    }

    get trackLabel() {
        return `${this.snap?.track} track`;
    }

    get cgpaLabel() {
        const s = this.snap || {};
        if (s.cgpa === null || s.cgpa === undefined) {
            return 'CGPA not added';
        }
        const state = { Verified: 'verified', Rejected: 'not accepted' }[s.cgpaStatus] || 'not verified yet';
        return `CGPA ${s.cgpa} (${state})`;
    }

    get backlogLabel() {
        const n = Number(this.snap?.backlogs || 0);
        return n === 0 ? 'No active backlogs' : `${n} active ${n === 1 ? 'backlog' : 'backlogs'}`;
    }

    get backlogClass() {
        return 'pr-pill' + (Number(this.snap?.backlogs || 0) > 0 ? ' orange' : '');
    }

    get showResetButton() {
        return this.canResetSetup && this.snap && !this.confirmingReset;
    }

    get showResetConfirm() {
        return this.canResetSetup && this.snap && this.confirmingReset;
    }

    handleAskReset() {
        this.resetMessage = '';
        this.confirmingReset = true;
    }

    handleCancelReset() {
        this.confirmingReset = false;
    }

    async handleConfirmReset() {
        this.resetting = true;
        try {
            await resetSetup({ studentId: this._studentId });
            const name = this.snap.name;
            await this.load();
            this.resetMessage = `Setup reset. ${name} will go through setup again at their next login; their answers are kept.`;
        } catch (error) {
            this.errorMessage = error?.body?.message || 'Setup could not be reset.';
        } finally {
            this.resetting = false;
            this.confirmingReset = false;
        }
    }

    get isLoading() {
        return !this.snap && !this.errorMessage;
    }

    get scoreLabel() {
        return this.snap?.score === null || this.snap?.score === undefined ? '--' : this.snap.score;
    }

    get bandClass() {
        return 'pr-pill ' + (BAND_PILLS[this.snap?.band] || '');
    }

    get changeLabel() {
        const now = this.snap?.score;
        const before = this.snap?.previousScore;
        if (now === null || now === undefined || before === null || before === undefined) {
            return '';
        }
        const diff = Math.round((now - before) * 10) / 10;
        if (diff === 0) {
            return 'No change since last check';
        }
        return (diff > 0 ? '▲ +' : '▼ ') + diff + ' since last check';
    }

    get changeClass() {
        const now = this.snap?.score;
        const before = this.snap?.previousScore;
        return 'change ' + (now > before ? 'up' : now < before ? 'down' : '');
    }

    get coverageLabel() {
        const c = this.snap?.coverage;
        return c === null || c === undefined ? '' : `Based on ${c}% of the role's areas`;
    }

    get initials() {
        return (this.snap?.name || '?').split(' ').map((p) => p.charAt(0)).join('').slice(0, 2).toUpperCase();
    }

    get ringStyle() {
        return `--p:${Number(this.snap?.score || 0)}`;
    }

    get mentorLabel() {
        return this.snap?.mentorName || 'No mentor assigned';
    }

    get areaRows() {
        return (this.snap?.areas || []).map((a, i) => {
            const score = a.assessed ? Number(a.score) : 0;
            return {
                rowKey: `area-${i}`,
                label: a.label,
                scoreLabel: a.assessed ? a.score : 'Not assessed',
                barClass: 'pr-bar-fill' + (!a.assessed ? ' none' : a.meetsTarget ? '' : ' short'),
                barStyle: `width:${Math.max(0, Math.min(100, score))}%`,
                hasTarget: a.required !== null && a.required !== undefined,
                markerStyle: `left:${Math.max(0, Math.min(100, Number(a.required || 0)))}%`,
                title: a.required === null || a.required === undefined ? '' : `Target ${a.required}`
            };
        });
    }

    get hasGaps() {
        return (this.snap?.topGaps || []).length > 0;
    }

    get gapChips() {
        return (this.snap?.topGaps || []).map((g, i) => ({ rowKey: `gap-${i}`, label: g, rank: i + 1, tileClass: 'pr-tile gap ' + TILE_COLOURS[i % TILE_COLOURS.length] }));
    }

    get actionsLabel() {
        return `${this.snap?.actionsDone ?? 0} / ${this.snap?.actionsTotal ?? 0}`;
    }

    get progressStyle() {
        const total = this.snap?.actionsTotal || 0;
        const pct = total === 0 ? 0 : Math.round((100 * (this.snap.actionsDone || 0)) / total);
        return `width:${pct}%`;
    }

    get overdueClass() {
        return 'pr-big' + (this.snap?.actionsOverdue > 0 ? ' warn' : '');
    }

    get planClass() {
        return 'pr-pill ' + (PLAN_PILLS[this.snap?.planStatus] || '');
    }

    get planDateLabel() {
        return this.snap?.planDate
            ? new Date(this.snap.planDate + 'T00:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' })
            : '';
    }

    handleBack() {
        this.dispatchEvent(new CustomEvent('close'));
    }

    handleOpenRecord() {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: this._studentId, objectApiName: 'Student_Profile__c', actionName: 'view' }
        });
    }
}
