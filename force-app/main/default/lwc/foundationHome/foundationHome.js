import { LightningElement } from 'lwc';
import { peek, remember } from 'c/dataCache';
import getHome from '@salesforce/apex/FoundationController.getHome';
import reopenAtTrack from '@salesforce/apex/SetupWizardController.reopenAtTrack';

const DATE_FORMAT = new Intl.DateTimeFormat('en-IN', { day: 'numeric', month: 'short', year: 'numeric' });

export default class FoundationHome extends LightningElement {
    home;
    error = '';
    busy = false;
    // From the foundations panel: role skills come next once every area reaches the target.
    foundationsMet = false;
    target;

    connectedCallback() {
        this.home = peek('foundationHome');
        this.load();
    }

    async load() {
        try {
            this.home = await getHome();
            remember('foundationHome', this.home);
        } catch (e) {
            this.error = e?.body?.message || e?.message || 'Your dashboard could not load.';
        }
    }

    get isLoading() { return !this.home && !this.error; }
    get hasAptitude() { return (this.home?.aptitude || []).length > 0; }
    get aptitudeLabel() { return this.hasAptitude ? String(this.home.latestAptitude) : '–'; }

    get changePill() {
        const c = this.home?.aptitudeChange;
        if (c === null || c === undefined) {
            return this.hasAptitude ? { text: 'Baseline set', className: 'pr-pill sky' } : { text: 'Not taken yet', className: 'pr-pill' };
        }
        if (c > 0) return { text: `Up ${c} since your first`, className: 'pr-pill lime' };
        if (c < 0) return { text: `Down ${Math.abs(c)} since your first`, className: 'pr-pill orange' };
        return { text: 'Same as your first', className: 'pr-pill sky' };
    }

    get aptitudeNote() {
        if (!this.hasAptitude) {
            return 'A 15-minute check of quant, logical and verbal reasoning. It sets your starting point.';
        }
        const d = this.home.daysSinceAptitude;
        const when = d === 0 ? 'today' : d === 1 ? 'yesterday' : `${d} days ago`;
        return this.home.retakeDue
            ? `Last taken ${when}. Retake it this semester to see how far you have come.`
            : `Last taken ${when}. Retake it once a semester to track your progress.`;
    }

    get aptitudeButton() {
        return this.hasAptitude ? 'Retake the aptitude check' : 'Take the aptitude check';
    }

    get canTakeAptitude() { return Boolean(this.home?.aptitudeTestId); }

    get attempts() {
        return (this.home?.aptitude || []).slice(-6).map((a, i) => ({
            key: `${a.takenOn}-${i}`,
            date: DATE_FORMAT.format(new Date(a.takenOn + 'T00:00:00')),
            score: a.score,
            barStyle: `width:${Math.max(2, Math.min(100, a.score))}%`
        }));
    }

    get showRetakeHint() { return (this.home?.aptitude || []).length === 1; }

    get roles() {
        return (this.home?.roles || []).map((r) => ({
            ...r,
            progress: `${r.have} of ${r.skills.length} skills in your list`,
            skillRows: r.skills.map((s) => ({
                name: s.name,
                have: s.have,
                className: 'skill' + (s.have ? ' have' : ''),
                label: s.have ? 'In your list' : 'To build'
            }))
        }));
    }

    get hasRoles() { return this.roles.length > 0; }
    get interests() { return this.home?.interests || []; }
    get hasInterests() { return this.interests.length > 0; }

    get skillsHave() {
        return (this.home?.roles || []).reduce((n, r) => n + r.have, 0);
    }
    get skillsTotal() {
        return (this.home?.roles || []).reduce((n, r) => n + r.skills.length, 0);
    }

    handleFoundations(event) {
        this.foundationsMet = event.detail.allMet;
        this.target = event.detail.target;
    }

    get rolesNote() {
        const picked = this.home?.rolesChosen ? 'The roles you picked' : 'Roles that match your interests';
        if (this.foundationsMet) {
            return `${picked}. Your foundations are strong, so start building the skills these roles need.`;
        }
        return `${picked}. Role skills come next, once every foundation area reaches ${this.target || 65}. You can look at them now.`;
    }

    get skillsNote() {
        return this.home?.rolesChosen ? 'For the roles you picked.' : 'For roles that match your interests.';
    }

    handleAptitude() {
        this.dispatchEvent(new CustomEvent('navigate', {
            detail: { page: 'tests', assessmentId: this.home.aptitudeTestId }
        }));
    }

    handleResume() {
        this.dispatchEvent(new CustomEvent('navigate', { detail: { page: 'resume' } }));
    }

    async handleSwitch() {
        this.busy = true;
        try {
            await reopenAtTrack();
            this.dispatchEvent(new CustomEvent('reopensetup'));
        } catch (e) {
            this.error = e?.body?.message || e?.message || 'Setup could not be reopened.';
        } finally {
            this.busy = false;
        }
    }
}
