import { LightningElement, api } from 'lwc';
import { peek, remember } from 'c/dataCache';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getOverview from '@salesforce/apex/MentorController.getOverview';
import verifySkill from '@salesforce/apex/MentorController.verifySkill';
import verifyAchievement from '@salesforce/apex/MentorController.verifyAchievement';
import verifyCgpa from '@salesforce/apex/MentorController.verifyCgpa';
import reviewPlan from '@salesforce/apex/MentorController.reviewPlan';

const BAND_PILLS = { Ready: 'lime', 'Almost Ready': 'sky', Developing: 'orange', 'At Risk': 'orange', Foundation: 'teal' };
const BAND_FILTERS = ['All', 'At Risk', 'Developing', 'Almost Ready', 'Ready', 'Provisional', 'Not Assessed', 'Foundation'];
const TILE_COLOURS = ['orange', 'violet', 'pink', 'teal', 'sky'];

export default class MentorDashboard extends NavigationMixin(LightningElement) {
    // Inside the Placement Portal, a click on a mentee opens the portal's snapshot instead of the record page.
    @api portalMode = false;
    // overview | verify | plans. Empty shows every section (the standalone Mentor Dashboard tab).
    @api view;
    bandFilter = 'All';
    overview;
    errorMessage = '';
    // loading | idle | saving
    state = 'loading';
    proficiencyEdits = {};
    commentEdits = {};
    // The queue item being rejected, and the reason typed for the student.
    rejectingId;
    rejectReason = '';
    // Which plans are expanded, and which accordion sections are open inside them.
    openPlans = {};
    openSections = {};

    connectedCallback() {
        this.overview = peek('mentorOverview');
        this.load();
    }

    get showSkeleton() { return this.isBusy && !this.overview; }
    get showSpinner() { return this.isBusy && Boolean(this.overview); }
    get refreshClass() { return this.showSpinner ? 'pr-circ spinning' : 'pr-circ'; }

    get isBusy() {
        return this.state !== 'idle';
    }

    get hasMentees() {
        return (this.overview?.mentees || []).length > 0;
    }

    get menteeCount() {
        return (this.overview?.mentees || []).length;
    }

    get queueCount() {
        return (this.overview?.queue || []).length;
    }

    get planCount() {
        return (this.overview?.plans || []).length;
    }

    get atRiskCount() {
        return this.overview?.atRiskCount || 0;
    }

    get hasQueue() {
        return this.queueCount > 0;
    }

    get hasPlans() {
        return this.planCount > 0;
    }

    get showOverview() {
        return !this.view || this.view === 'overview';
    }

    get showVerify() {
        return !this.view || this.view === 'verify';
    }

    get showPlans() {
        return !this.view || this.view === 'plans';
    }

    get readyCount() {
        return (this.overview?.mentees || []).filter((m) => m.band === 'Ready').length;
    }

    get attentionCount() {
        return (this.overview?.mentees || []).filter((m) => m.band === 'Developing' || m.band === 'At Risk').length;
    }

    get bandOptions() {
        return BAND_FILTERS.map((b) => ({ value: b, label: b === 'All' ? 'All' : b, className: 'pr-chip' + (b === this.bandFilter ? ' on' : '') }));
    }

    get menteeRows() {
        return (this.overview?.mentees || [])
            .filter((m) => this.bandFilter === 'All' || m.band === this.bandFilter)
            .map((m, i) => {
                const done = m.completedActions || 0;
                const total = m.totalActions || 0;
                return {
                    ...m,
                    initials: (m.name || '?').split(' ').map((p) => p.charAt(0)).join('').slice(0, 2).toUpperCase(),
                    avatarClass: 'pr-avatar sm c' + ((i % 5) + 1),
                    scoreLabel: m.score === null || m.score === undefined ? '--' : Math.round(m.score),
                    ringStyle: `--p:${Number(m.score || 0)}`,
                    bandClass: 'pr-pill band ' + (BAND_PILLS[m.band] || ''),
                    taskStyle: `width:${total ? Math.min(100, Math.round((100 * done) / total)) : 0}%`,
                    taskLabel: total ? `${done} of ${total} done` : 'No tasks yet',
                    hasOverdue: m.overdueActions > 0,
                    overdueLabel: `${m.overdueActions} overdue`,
                    hasPending: m.pendingItems > 0,
                    pendingLabel: `${m.pendingItems} to verify`
                };
            });
    }

    get noFilteredMentees() {
        return this.menteeRows.length === 0;
    }

    get queueRows() {
        return (this.overview?.queue || []).map((q) => ({
            ...q,
            isSkill: q.kind === 'Skill',
            proficiencyValue: this.proficiencyEdits[q.recordId] ?? q.proficiency,
            kindLabel: q.kind,
            rejecting: this.rejectingId === q.recordId,
            tileClass: 'pr-tile evidence ' + TILE_COLOURS[(this.overview.queue.indexOf(q)) % TILE_COLOURS.length]
        }));
    }

    get planRows() {
        return (this.overview?.plans || []).map((p) => {
            const expanded = Boolean(this.openPlans[p.analysisId]);
            const recOpen = this.sectionOpen(p.analysisId, 'rec');
            const roadOpen = this.sectionOpen(p.analysisId, 'road');
            return {
                ...p,
                commentValue: this.commentEdits[p.analysisId] || '',
                expanded,
                expandedAria: String(expanded),
                recAria: String(recOpen),
                roadAria: String(roadOpen),
                toggleLabel: expanded ? 'Hide recommendations and roadmap' : 'Show recommendations and roadmap',
                toggleIcon: expanded ? 'utility:chevronup' : 'utility:chevrondown',
                bodyClass: 'collapse' + (expanded ? ' open' : ''),
                recKey: `${p.analysisId}-rec`,
                roadKey: `${p.analysisId}-road`,
                recOpen,
                roadOpen,
                recIcon: recOpen ? 'utility:chevrondown' : 'utility:chevronright',
                roadIcon: roadOpen ? 'utility:chevrondown' : 'utility:chevronright',
                recClass: 'collapse' + (recOpen ? ' open' : ''),
                roadClass: 'collapse' + (roadOpen ? ' open' : ''),
                recHeadClass: 'acc-head' + (recOpen ? ' active' : ''),
                roadHeadClass: 'acc-head' + (roadOpen ? ' active' : '')
            };
        });
    }

    // Recommendations start open, the roadmap starts closed.
    sectionOpen(id, part) {
        const value = this.openSections[`${id}-${part}`];
        return value === undefined ? part === 'rec' : value;
    }

    handleTogglePlan(event) {
        const id = event.currentTarget.dataset.id;
        this.openPlans = { ...this.openPlans, [id]: !this.openPlans[id] };
    }

    handleToggleSection(event) {
        const { id, part } = event.currentTarget.dataset;
        this.openSections = { ...this.openSections, [`${id}-${part}`]: !this.sectionOpen(id, part) };
    }

    async load() {
        this.state = this.overview ? 'idle' : 'loading';
        this.errorMessage = '';
        try {
            this.overview = await getOverview();
            remember('mentorOverview', this.overview);
        } catch (error) {
            this.errorMessage = this.reduceError(error);
        } finally {
            this.state = 'idle';
        }
    }

    handleBand(event) {
        this.bandFilter = event.currentTarget.dataset.band;
    }

    handleGo(event) {
        this.dispatchEvent(new CustomEvent('navigate', { detail: { page: event.currentTarget.dataset.page } }));
    }

    handleOpenStudent(event) {
        if (this.portalMode) {
            this.dispatchEvent(new CustomEvent('openstudent', { detail: { studentId: event.currentTarget.dataset.id } }));
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: event.currentTarget.dataset.id,
                objectApiName: 'Student_Profile__c',
                actionName: 'view'
            }
        });
    }

    handleProficiency(event) {
        this.proficiencyEdits = { ...this.proficiencyEdits, [event.target.dataset.id]: event.target.value };
    }

    handleComment(event) {
        this.commentEdits = { ...this.commentEdits, [event.target.dataset.id]: event.target.value };
    }

    async handleVerify(event) {
        const { id, decision } = event.currentTarget.dataset;
        const item = (this.overview?.queue || []).find((q) => q.recordId === id);
        const approve = decision === 'approve';
        const notes = approve ? null : this.rejectReason.trim();
        const saved = await this.run(
            () => this.decide(item, approve, notes),
            approve ? 'Verified. The score has been updated.' : 'Sent back. The student can see your reason.'
        );
        if (saved) {
            this.handleCancelReject();
        }
    }

    decide(item, approve, notes) {
        const id = item.recordId;
        if (item.kind === 'Skill') {
            const typed = this.proficiencyEdits[id];
            return verifySkill({ skillId: id, approve, proficiency: approve && typed ? Number(typed) : null, notes });
        }
        if (item.kind === 'CGPA') {
            return verifyCgpa({ studentId: id, approve, cgpa: item.cgpa, notes });
        }
        return verifyAchievement({ achievementId: id, approve, notes });
    }

    get reasonMissing() {
        return this.isBusy || !this.rejectReason.trim();
    }

    handleAskReject(event) {
        this.rejectingId = event.currentTarget.dataset.id;
        this.rejectReason = '';
    }

    handleCancelReject() {
        this.rejectingId = undefined;
        this.rejectReason = '';
    }

    handleReason(event) {
        this.rejectReason = event.target.value || '';
    }

    async handleReview(event) {
        const { id, decision } = event.currentTarget.dataset;
        const approve = decision === 'approve';
        await this.run(
            () => reviewPlan({ analysisId: id, approve, comments: this.commentEdits[id] || null }),
            approve ? 'Plan approved. The student can see it now.' : 'Changes requested.'
        );
    }

    async run(action, successMessage) {
        this.state = 'saving';
        this.errorMessage = '';
        try {
            this.overview = await action();
            this.dispatchEvent(new ShowToastEvent({ title: successMessage, variant: 'success' }));
            // Lets the portal refresh its menu badges.
            this.dispatchEvent(new CustomEvent('changed'));
            return true;
        } catch (error) {
            this.errorMessage = this.reduceError(error);
            return false;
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
