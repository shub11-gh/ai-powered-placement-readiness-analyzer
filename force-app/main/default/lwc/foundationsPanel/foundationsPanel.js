import { LightningElement, api } from 'lwc';
import { peek, remember } from 'c/dataCache';
import getFoundations from '@salesforce/apex/FoundationController.getFoundations';

const STATUS_PILLS = { Strong: 'pr-pill lime', 'Needs work': 'pr-pill orange', 'Not taken': 'pr-pill', 'No test yet': 'pr-pill' };

/**
 * The core areas every student builds first. One panel, two uses:
 *  - mode "foundation" (Foundation track home): "Your foundations", with the next area to work on.
 *  - mode "check" (Placement track dashboard): "Basics check", flagging any weak basic even
 *    when the overall readiness score looks fine.
 */
export default class FoundationsPanel extends LightningElement {
    @api mode = 'foundation';

    data;
    error = '';

    connectedCallback() {
        this.data = peek('foundations');
        this.load();
    }

    async load() {
        try {
            this.data = await getFoundations();
            remember('foundations', this.data);
            this.dispatchEvent(new CustomEvent('loaded', { detail: { allMet: this.data.allMet, target: this.data.target } }));
        } catch (e) {
            this.error = e?.body?.message || e?.message || 'Your foundations could not load.';
        }
    }

    get isLoading() { return !this.data && !this.error; }
    get isCheck() { return this.mode === 'check'; }
    get title() { return this.isCheck ? 'Basics check' : 'Your foundations'; }
    get description() {
        const t = this.data?.target;
        return this.isCheck
            ? `Every role needs these basics. Anything below ${t} needs work, even if your overall score looks good.`
            : `Build these first: every role needs them. Aim for ${t} or more in each, then move on to role skills.`;
    }

    get summary() {
        if (!this.data) return '';
        const tested = this.data.areas.filter((a) => a.score !== null && a.score !== undefined).length;
        if (!tested) return 'No tests taken yet';
        return `${this.data.areasMet} of ${this.data.areas.length} areas at ${this.data.target} or above`;
    }

    get summaryClass() {
        return this.data?.allMet ? 'pr-pill lime' : 'pr-pill';
    }

    get rows() {
        const target = this.data?.target || 65;
        return (this.data?.areas || []).map((a) => {
            const scored = a.score !== null && a.score !== undefined;
            const showNext = !this.isCheck && a.isNext;
            return {
                ...a,
                scoreLabel: scored ? String(a.score) : '–',
                statusClass: STATUS_PILLS[a.status] || 'pr-pill',
                rowClass: 'area' + (showNext ? ' next' : ''),
                showNext,
                fillClass: 'fill' + (scored && a.score >= target ? ' ok' : ''),
                fillStyle: `width:${scored ? Math.max(2, Math.min(100, a.score)) : 0}%`,
                markStyle: `left:${target}%`,
                canTest: Boolean(a.assessmentId),
                buttonLabel: scored ? 'Retake' : 'Take test',
                buttonClass: 'pr-btn small' + (showNext ? '' : ' ghost')
            };
        });
    }

    get footNote() {
        if (!this.data) return '';
        if (this.data.areasWithTests < this.data.areas.length) {
            return 'Areas marked "No test yet" will open once the placement cell adds a test for them.';
        }
        return '';
    }

    handleTest(event) {
        this.dispatchEvent(new CustomEvent('navigate', {
            detail: { page: 'tests', assessmentId: event.currentTarget.dataset.id },
            bubbles: true,
            composed: true
        }));
    }
}
