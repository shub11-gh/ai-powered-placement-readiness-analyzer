import { LightningElement } from 'lwc';
import { peek, remember } from 'c/dataCache';
import getDashboard from '@salesforce/apex/StudentDashboardController.getDashboard';

const BAND_PILLS = { Ready: 'lime', 'Almost Ready': 'sky', Developing: 'orange', 'At Risk': 'orange' };
// The level every basic should reach, the same as the Basics check.
const BASICS_TARGET = 65;
const TILE_COLOURS = ['orange', 'violet', 'pink', 'teal'];
// Older score snapshots are lighter teal, the latest is full teal.
const TREND_SHADES = ['#e6e7ea', '#d5f5ef', '#b8efe6', '#8ee8da', '#5eead4', '#2dd4bf', '#14b8a6'];

export default class StudentDashboard extends LightningElement {
    dashboard;
    error;
    isRefreshing = false;
    showPlan = false;

    // Shows the last dashboard at once, then always loads it fresh, so a test, task or plan
    // finished a moment ago is counted a second later.
    connectedCallback() {
        this.dashboard = peek('studentDashboard');
        this.load();
    }

    async load() {
        try {
            this.dashboard = await getDashboard();
            remember('studentDashboard', this.dashboard);
            this.error = undefined;
        } catch (error) {
            this.error = this.reduceError(error);
            this.dashboard = undefined;
        }
    }

    get isLoading() {
        return !this.dashboard && !this.error;
    }

    // ---- readiness card
    get scoreLabel() {
        const s = this.dashboard?.readinessScore;
        return s === null || s === undefined ? '--' : s;
    }

    get ringStyle() {
        return `--p:${Number(this.dashboard?.readinessScore || 0)}`;
    }

    get ringLabel() {
        const s = this.dashboard?.readinessScore;
        return s === null || s === undefined ? '--' : `${Math.round(s)}%`;
    }

    get bandClass() {
        return 'pr-pill ' + (BAND_PILLS[this.dashboard?.readinessStatus] || '');
    }

    get changeNote() {
        const trend = this.dashboard?.trend || [];
        if (trend.length < 2) {
            return this.dashboard?.readinessRole ? `Scored for ${this.dashboard.readinessRole}.` : 'Take a test to get your first score.';
        }
        const diff = Math.round((trend[trend.length - 1].score - trend[trend.length - 2].score) * 10) / 10;
        if (diff > 0) {
            return `Up ${diff} points since your last check.`;
        }
        if (diff < 0) {
            return `Down ${Math.abs(diff)} points since your last check.`;
        }
        return 'No change since your last check.';
    }

    get isProvisional() {
        const c = this.dashboard?.readinessCoverage;
        return c !== null && c !== undefined && c < 50;
    }

    // A high average can hide one weak basic, so name it beside the band.
    get weakAreas() {
        if (!['Ready', 'Almost Ready'].includes(this.dashboard?.readinessStatus)) {
            return [];
        }
        return (this.dashboard?.dimensions || [])
            .filter((d) => d.assessed && d.code !== 'profile' && Number(d.score) < BASICS_TARGET);
    }

    get hasWeakAreas() {
        return this.weakAreas.length > 0;
    }

    get weakAreaText() {
        return this.weakAreas.map((d) => `${d.label} (${d.score})`).join(', ');
    }

    // ---- other numbers
    get averageClass() {
        const a = Number(this.dashboard?.assessmentAverage || 0);
        return 'pr-pill ' + (a >= 70 ? 'lime' : a >= 50 ? 'sky' : 'orange');
    }

    get averageLabel() {
        const a = Number(this.dashboard?.assessmentAverage || 0);
        if (!this.dashboard?.assessmentCount) {
            return 'No tests yet';
        }
        return a >= 70 ? 'Good' : a >= 50 ? 'Fair' : 'Needs work';
    }

    // ---- areas
    get hasDimensions() {
        return (this.dashboard?.dimensions || []).length > 0;
    }

    get dimensionRows() {
        return (this.dashboard?.dimensions || []).map((d) => {
            const score = d.assessed ? Number(d.score) : 0;
            const hasTarget = d.required !== null && d.required !== undefined;
            return {
                ...d,
                scoreLabel: d.assessed ? d.score : 'Not assessed',
                barClass: 'pr-bar-fill' + (!d.assessed ? ' none' : d.meetsBenchmark ? '' : ' short'),
                barStyle: `width:${Math.max(0, Math.min(100, score))}%`,
                hasTarget,
                markerStyle: `left:${Math.max(0, Math.min(100, Number(d.required || 0)))}%`,
                title: hasTarget ? `Target ${d.required}` : ''
            };
        });
    }

    get roleName() {
        return this.dashboard?.readinessRole || this.dashboard?.targetRole || 'your role';
    }

    // ---- gaps as tiles
    get hasGaps() {
        return (this.dashboard?.gaps || []).length > 0;
    }

    get gapTiles() {
        return (this.dashboard?.gaps || []).slice(0, 4).map((g, i) => ({
            ...g,
            rowKey: `${g.label}-${i}`,
            rank: i + 1,
            tileClass: 'pr-tile gap ' + TILE_COLOURS[i % TILE_COLOURS.length]
        }));
    }

    // ---- trend
    get hasTrend() {
        return (this.dashboard?.trend || []).length > 0;
    }

    get trendBars() {
        const trend = this.dashboard?.trend || [];
        return trend.map((t, index) => {
            const shade = TREND_SHADES[Math.max(0, TREND_SHADES.length - (trend.length - index))];
            return {
                rowKey: `trend-${index}`,
                scoreLabel: t.score,
                dateLabel: t.assessedOn
                    ? new Date(t.assessedOn).toLocaleDateString(undefined, { day: 'numeric', month: 'short' })
                    : '',
                barStyle: `height:${Math.max(6, Math.min(100, Number(t.score || 0)))}%;background:${shade}`,
                title: `${t.score} (${t.band || ''})`
            };
        });
    }

    // ---- mentor and career plan
    get mentorName() {
        return this.dashboard?.mentorName || 'No mentor assigned yet';
    }

    get mentorInitials() {
        const n = this.dashboard?.mentorName;
        if (!n) {
            return '?';
        }
        return n.split(' ').map((p) => p.charAt(0)).join('').slice(0, 2).toUpperCase();
    }

    get hasAnalysis() {
        return Boolean(this.dashboard && (this.dashboard.aiRecommendations || this.dashboard.learningRoadmap));
    }

    get hasMentor() {
        return Boolean(this.dashboard?.mentorName);
    }

    // The pill and note follow who can review the plan: no mentor means nobody is reviewing it.
    get reviewLabel() {
        if (!this.hasMentor) {
            return 'No mentor';
        }
        if (!this.hasAnalysis) {
            return 'No plan yet';
        }
        const s = this.dashboard.planReviewStatus;
        return s === 'Approved' ? 'Approved' : s === 'Changes Requested' ? 'Changes asked' : 'Awaiting review';
    }

    get reviewClass() {
        if (!this.hasMentor || !this.hasAnalysis) {
            return 'pr-pill';
        }
        const s = this.dashboard.planReviewStatus;
        return 'pr-pill ' + (s === 'Approved' ? 'lime' : s === 'Changes Requested' ? 'orange' : 'sky');
    }

    get mentorNote() {
        if (!this.hasMentor) {
            return 'Ask your placement coordinator to assign one. Your mentor verifies your skills and reviews your career plan.';
        }
        if (!this.hasAnalysis) {
            return 'Create a career plan and your mentor will review it.';
        }
        const s = this.dashboard.planReviewStatus;
        if (s === 'Approved') {
            return 'Your mentor approved your career plan.';
        }
        if (s === 'Changes Requested') {
            return this.dashboard.mentorComments || 'Your mentor asked for changes to your plan.';
        }
        return 'Your mentor has not reviewed your career plan yet.';
    }

    get planToggleLabel() {
        return this.showPlan ? 'Hide plan' : 'Show plan';
    }

    get planBodyClass() {
        return 'collapse' + (this.showPlan ? ' open' : '');
    }

    get analysisDateLabel() {
        if (!this.dashboard?.analysisDate) {
            return '';
        }
        return new Date(this.dashboard.analysisDate + 'T00:00:00').toLocaleDateString(undefined, {
            day: 'numeric', month: 'short', year: 'numeric'
        });
    }

    // ---- actions
    handleGo(event) {
        this.dispatchEvent(new CustomEvent('navigate', { detail: { page: event.currentTarget.dataset.page } }));
    }

    // Pass on a page change asked for by the embedded action plan.
    handleForward(event) {
        this.dispatchEvent(new CustomEvent('navigate', { detail: event.detail }));
    }

    handleTogglePlan() {
        this.showPlan = !this.showPlan;
    }

    async handleRefresh() {
        this.isRefreshing = true;
        try {
            await this.load();
        } finally {
            this.isRefreshing = false;
        }
    }

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((item) => item.message).join(', ');
        }
        return error?.body?.message || error?.message || 'Unable to load dashboard data.';
    }
}
