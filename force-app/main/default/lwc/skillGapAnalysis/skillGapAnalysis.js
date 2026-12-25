import { LightningElement, api } from 'lwc';
import { peek, remember } from 'c/dataCache';
import analyzeStudent from '@salesforce/apex/SkillGapAnalysisController.analyzeStudent';
import getAiPlanStatus from '@salesforce/apex/SkillGapAnalysisController.getAiPlanStatus';
import getCareerPlan from '@salesforce/apex/SkillGapAnalysisController.getCareerPlan';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

const POLL_INTERVAL_MS = 4000;
const POLL_LIMIT = 30; // about two minutes

// Shown in turn while the AI writes the plan.
const STAGES = [
    'Reading your scores and verified skills',
    'Comparing them with your target role',
    'Choosing the gaps that matter most',
    'Writing your recommendations',
    'Laying out your 8-week roadmap',
    'Almost there'
];

export default class SkillGapAnalysis extends LightningElement {
    @api recordId;

    // Live skill comparison with the target role.
    analysis;
    comparisonError = '';
    // The latest saved plan (AiPlanStatus from the server), whatever its state.
    aiPlan;
    hasMentor = false;
    isLoading = true;
    errorMessage = '';
    // AI plan state: none | generating | completed | failed | timeout
    aiState = 'none';
    aiError = '';
    pollTimer;
    pollCount = 0;

    // The page always starts from what the server has saved, so it agrees with the
    // dashboard and a plan being written is picked up again after the student leaves.
    connectedCallback() {
        this.load();
    }

    disconnectedCallback() {
        this.stopPolling();
    }

    applyCareerPlan(data) {
        this.analysis = data.comparison || undefined;
        this.comparisonError = data.comparisonError || '';
        this.hasMentor = Boolean(data.hasMentor);
        this.applyPlan(data.latest);
    }

    async load() {
        const key = 'careerPlan:' + (this.recordId || 'me');
        const cached = peek(key);
        if (cached && !this.analysis) {
            this.applyCareerPlan(cached);
        }
        this.isLoading = !cached;
        this.errorMessage = '';
        try {
            const data = await getCareerPlan({ studentProfileId: this.recordId });
            remember(key, data);
            this.applyCareerPlan(data);
            if (this.aiState === 'generating') {
                this.pollCount = 0;
                this.schedulePoll();
            }
        } catch (error) {
            this.errorMessage = this.reduceError(error, 'Unable to load your career plan.');
        } finally {
            this.isLoading = false;
        }
    }

    applyPlan(plan) {
        this.aiPlan = plan || undefined;
        if (!plan) {
            this.aiState = 'none';
        } else if (plan.status === 'Completed') {
            this.aiState = 'completed';
        } else if (plan.status === 'Failed') {
            this.aiState = 'failed';
            this.aiError = plan.errorDetails || 'The AI plan could not be written.';
        } else {
            this.aiState = 'generating';
        }
    }

    get aiGenerating() {
        return this.aiState === 'generating';
    }

    get aiCompleted() {
        return this.aiState === 'completed';
    }

    get aiFailed() {
        return this.aiState === 'failed' || this.aiState === 'timeout';
    }

    get hasPlanCard() {
        return this.aiState !== 'none';
    }

    get buttonLabel() {
        return this.aiState === 'none' ? 'Create plan' : 'Create new plan';
    }

    get buttonDisabled() {
        return this.isLoading || this.aiGenerating || Boolean(this.comparisonError);
    }

    get planDateLabel() {
        const d = this.aiPlan?.analysisDate;
        return d
            ? new Date(d + 'T00:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' })
            : '';
    }

    // The one place that says who wrote the plan and where its review stands.
    get planMeta() {
        if (this.aiGenerating) {
            return 'Being written by AI now.';
        }
        const date = this.planDateLabel ? `Created on ${this.planDateLabel}. ` : '';
        if (!this.aiCompleted) {
            return date;
        }
        if (!this.hasMentor) {
            return date + 'No mentor is assigned yet, so nobody has reviewed it.';
        }
        const s = this.aiPlan?.reviewStatus;
        if (s === 'Approved') {
            return date + 'Approved by your mentor.';
        }
        if (s === 'Changes Requested') {
            return date + 'Your mentor asked for changes.';
        }
        return date + 'Waiting for your mentor\'s review.';
    }

    get mentorAskedChanges() {
        return this.aiCompleted && this.hasMentor && this.aiPlan?.reviewStatus === 'Changes Requested'
            && Boolean(this.aiPlan?.mentorComments);
    }

    get stageText() {
        return STAGES[Math.min(this.pollCount, STAGES.length - 1)];
    }

    get stageSteps() {
        const current = Math.min(this.pollCount, STAGES.length - 1);
        return STAGES.slice(0, 5).map((label, i) => ({
            key: `stage-${i}`,
            label,
            className: 'step' + (i < current ? ' done' : i === current ? ' now' : '')
        }));
    }

    stopPolling() {
        if (this.pollTimer) {
            clearTimeout(this.pollTimer);
            this.pollTimer = undefined;
        }
    }

    schedulePoll() {
        this.stopPolling();
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.pollTimer = setTimeout(() => this.poll(), POLL_INTERVAL_MS);
    }

    async poll() {
        this.pollCount++;
        try {
            const result = await getAiPlanStatus({ analysisId: this.aiPlan.analysisId });
            if (result.status === 'Completed' || result.status === 'Failed') {
                this.applyPlan(result);
                return;
            }
        } catch (error) {
            this.aiError = this.reduceError(error, 'Unable to check the AI plan status.');
            this.aiState = 'failed';
            return;
        }
        if (this.pollCount >= POLL_LIMIT) {
            this.aiError = 'The plan is taking longer than usual. It will appear here and on your dashboard when it is ready.';
            this.aiState = 'timeout';
            return;
        }
        this.schedulePoll();
    }

    get showIntro() {
        return !this.isLoading && !this.errorMessage && this.aiState === 'none' && !this.comparisonError;
    }

    get hasAnalysis() {
        return Boolean(this.analysis);
    }

    get hasSkills() {
        return this.analysis?.skillGaps?.length > 0;
    }

    get skillRows() {
        if (!this.analysis?.skillGaps) {
            return [];
        }

        return this.analysis.skillGaps.map((skill, index) => ({
            ...skill,
            rowKey: skill.requiredSkillName + '-' + index,
            isMatched: skill.status === 'Matched',
            isMissing: skill.status === 'Missing Skill',
            isGap: skill.status === 'Proficiency Gap',
            statusClass:
                skill.status === 'Matched'
                    ? 'status-matched'
                    : skill.status === 'Missing Skill'
                        ? 'status-missing'
                        : 'status-gap',
            mandatoryLabel: skill.isMandatory
                ? 'Mandatory'
                : 'Optional'
        }));
    }

    get matchedCount() {
        return this.analysis?.skillGaps?.filter(
            skill => skill.status === 'Matched'
        ).length || 0;
    }

    // Same bands as the readiness score elsewhere in the portal.
    get readinessBandLabel() {
        const score = Number(this.readinessScore);
        if (Number.isNaN(score)) {
            return 'Not assessed';
        }
        if (score >= 80) {
            return 'Ready';
        }
        if (score >= 65) {
            return 'Almost ready';
        }
        return score >= 45 ? 'Developing' : 'At risk';
    }

    get mandatoryMissingCount() {
        return this.analysis?.skillGaps?.filter(
            skill => skill.status === 'Missing Skill' && skill.isMandatory
        ).length || 0;
    }

    get optionalMissingCount() {
        return this.analysis?.skillGaps?.filter(
            skill => skill.status === 'Missing Skill' && !skill.isMandatory
        ).length || 0;
    }

    get gapCount() {
        return this.analysis?.skillGaps?.filter(
            skill => skill.status === 'Proficiency Gap'
        ).length || 0;
    }

    get missingCount() {
        return this.mandatoryMissingCount + this.optionalMissingCount;
    }

    get readinessScore() {
        return this.analysis?.readinessScore ?? 0;
    }

    get totalRequirements() {
        return this.analysis?.totalRequirements || 0;
    }

    async handleAnalyze() {
        this.isLoading = true;
        this.errorMessage = '';
        this.stopPolling();
        try {
            const result = await analyzeStudent({ studentProfileId: this.recordId });
            this.analysis = result;
            this.applyPlan({ analysisId: result.analysisRecordId, status: 'Pending' });
            this.pollCount = 0;
            this.schedulePoll();
            this.dispatchEvent(new ShowToastEvent({
                title: 'Plan started',
                message: 'Your skills are compared. The AI is writing your plan now.',
                variant: 'success'
            }));
        } catch (error) {
            this.errorMessage = this.reduceError(error, 'Unable to create the plan.');
        } finally {
            this.isLoading = false;
        }
    }

    reduceError(error, fallback) {
        return error?.body?.message || error?.message || fallback;
    }
}
