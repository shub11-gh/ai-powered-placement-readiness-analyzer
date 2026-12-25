import { LightningElement } from 'lwc';
import getSetup from '@salesforce/apex/SetupWizardController.getSetup';
import saveConsent from '@salesforce/apex/SetupWizardController.saveConsent';
import saveAcademic from '@salesforce/apex/SetupWizardController.saveAcademic';
import saveTrack from '@salesforce/apex/SetupWizardController.saveTrack';
import saveInterests from '@salesforce/apex/SetupWizardController.saveInterests';
import getRoles from '@salesforce/apex/SetupWizardController.getRoles';
import finishFoundation from '@salesforce/apex/SetupWizardController.finishFoundation';
import getSkills from '@salesforce/apex/SetupWizardController.getSkills';
import addSkill from '@salesforce/apex/SetupWizardController.addSkill';
import removeSkill from '@salesforce/apex/SetupWizardController.removeSkill';
import saveSkillsStep from '@salesforce/apex/SetupWizardController.saveSkillsStep';
import saveGithub from '@salesforce/apex/SetupWizardController.saveGithub';
import getTests from '@salesforce/apex/SetupWizardController.getTests';
import finishPlacement from '@salesforce/apex/SetupWizardController.finishPlacement';
import startResumeAnalysis from '@salesforce/apex/ResumeService.startResumeAnalysis';
import getResumeStatus from '@salesforce/apex/ResumeService.getResumeStatus';

const FOUNDATION = 'Foundation';
const PLACEMENT = 'Placement';
const STEPS = {
    Foundation: ['Welcome', 'Academic details', 'Your track', 'Interests', 'Explore roles', 'Done'],
    Placement: ['Welcome', 'Academic details', 'Your track', 'Resume and skills', 'Coding profiles', 'Preferred Role', 'Done']
};
const MAX_INTERESTS = 5;
const POLL_MS = 4000;
const POLL_LIMIT = 30;

export default class SetupWizard extends LightningElement {
    setup;
    step = 1;
    busy = false;
    errorMessage = '';
    loadError = '';

    // Answers being edited on the current screen.
    consent = false;
    form = {};
    chosenTrack;
    interests = [];
    roles = [];
    exploreRoles = [];
    targetRole;
    skills = [];
    tests = [];
    github = '';
    resume;
    showAddSkill = false;
    newSkill = { name: '', category: '', level: '' };

    pollTimer;
    pollCount = 0;
    acceptedFormats = ['.pdf'];

    connectedCallback() {
        this.load();
    }

    disconnectedCallback() {
        clearTimeout(this.pollTimer);
    }

    async load() {
        try {
            this.apply(await getSetup());
            this.step = Math.max(1, Math.min(this.setup.step || 1, this.lastStep));
            if (this.setup.status === 'Completed') {
                this.step = this.lastStep;
            }
            await this.enterStep();
        } catch (error) {
            this.loadError = this.messageOf(error, 'Setup could not load. Refresh the page to try again.');
        }
    }

    // Copies the saved answers into the screen's fields.
    apply(setup) {
        this.setup = setup;
        this.consent = setup.consentGiven;
        this.form = {
            graduationYear: setup.graduationYear ?? '',
            cgpa: setup.cgpa ?? '',
            backlogs: setup.backlogs ?? 0,
            personalEmail: setup.personalEmail || '',
            linkedin: setup.linkedin || ''
        };
        this.chosenTrack = setup.track || setup.suggestedTrack || PLACEMENT;
        this.interests = [...(setup.interests || [])];
        this.exploreRoles = [...(setup.exploreRoles || [])];
        this.targetRole = setup.targetRole;
        this.github = setup.github || '';
    }

    // Loads what a step needs the first time it is shown.
    async enterStep() {
        this.errorMessage = '';
        if (this.isRoles || this.isReadiness) {
            this.roles = await getRoles();
        }
        if (this.isReadiness) {
            this.tests = await getTests();
        }
        if (this.isResume) {
            this.skills = await getSkills();
            await this.refreshResume();
        }
    }

    // ------------------------------------------------------------------ layout

    get isReady() { return Boolean(this.setup); }
    get track() { return this.chosenTrack; }
    get stepNames() { return STEPS[this.track] || STEPS[PLACEMENT]; }
    get lastStep() { return this.stepNames.length; }

    get sideSteps() {
        return this.stepNames.map((name, i) => {
            const n = i + 1;
            const done = n < this.step || (this.isDone && n === this.lastStep);
            return {
                key: name,
                name,
                mark: done ? '✓' : String(n),
                className: 'st' + (done ? ' done' : n === this.step ? ' now' : '')
            };
        });
    }

    get kicker() {
        if (this.isDone) {
            return 'Setup complete';
        }
        return this.step > 3 ? `Step ${this.step} · ${this.track} track` : `Step ${this.step}`;
    }

    get isWelcome() { return this.step === 1; }
    get isAcademic() { return this.step === 2; }
    get isTrack() { return this.step === 3; }
    get isInterests() { return this.track === FOUNDATION && this.step === 4; }
    get isRoles() { return this.track === FOUNDATION && this.step === 5; }
    get isResume() { return this.track === PLACEMENT && this.step === 4; }
    get isCoding() { return this.track === PLACEMENT && this.step === 5; }
    get isReadiness() { return this.track === PLACEMENT && this.step === 6; }
    get isDone() { return this.step === this.lastStep; }
    get isFoundation() { return this.track === FOUNDATION; }
    get showBack() { return this.step > 1 && !this.isDone; }

    // ------------------------------------------------------------------ step 1

    get startDisabled() { return this.busy || !this.consent; }

    handleConsent(event) {
        this.consent = event.target.checked;
    }

    async handleStart() {
        await this.save(() => saveConsent({ agreed: this.consent }));
    }

    // ------------------------------------------------------------------ step 2

    handleField(event) {
        this.form = { ...this.form, [event.target.dataset.field]: event.target.value };
    }

    async handleAcademic() {
        const num = (v) => (v === '' || v === null || v === undefined ? null : Number(v));
        await this.save(() => saveAcademic({
            graduationYear: num(this.form.graduationYear),
            cgpa: num(this.form.cgpa),
            backlogs: num(this.form.backlogs),
            personalEmail: this.form.personalEmail,
            linkedin: this.form.linkedin
        }), () => {
            // The suggestion follows the graduation year until the student picks a track.
            if (!this.setup.track) {
                this.chosenTrack = this.setup.suggestedTrack;
            }
        });
    }

    // ------------------------------------------------------------------ step 3

    get trackLead() {
        const year = this.setup?.graduationYear;
        const suggested = this.setup?.suggestedTrack;
        return year
            ? `You graduate in ${year}, so we suggest the ${suggested} track. You can switch if the other one fits you better.`
            : `We suggest the ${suggested} track. You can switch if the other one fits you better.`;
    }

    get foundationCardClass() { return 'track' + (this.track === FOUNDATION ? ' sel' : ''); }
    get placementCardClass() { return 'track' + (this.track === PLACEMENT ? ' sel' : ''); }
    get foundationSuggested() { return this.setup?.suggestedTrack === FOUNDATION; }
    get placementSuggested() { return this.setup?.suggestedTrack === PLACEMENT; }
    get foundationPressed() { return String(this.track === FOUNDATION); }
    get placementPressed() { return String(this.track === PLACEMENT); }

    handlePickTrack(event) {
        this.chosenTrack = event.currentTarget.dataset.track;
    }

    async handleTrack() {
        await this.save(() => saveTrack({ track: this.chosenTrack }));
    }

    // ------------------------------------------------------------------ Foundation: interests and roles

    get interestChips() {
        return (this.setup?.interestOptions || []).map((name) => {
            const on = this.interests.includes(name);
            return { name, pressed: String(on), className: 'ch' + (on ? ' on' : '') };
        });
    }

    get interestNote() {
        const n = this.interests.length;
        if (!n) {
            return `Pick up to ${MAX_INTERESTS}.`;
        }
        return n >= MAX_INTERESTS
            ? `${n} selected, the most you can pick. Next you'll see the roles that match them.`
            : `${n} selected. Next you'll see the roles that match them.`;
    }

    get interestsDisabled() { return this.busy || this.interests.length === 0; }

    handleInterest(event) {
        const name = event.currentTarget.dataset.name;
        if (this.interests.includes(name)) {
            this.interests = this.interests.filter((i) => i !== name);
        } else if (this.interests.length < MAX_INTERESTS) {
            this.interests = [...this.interests, name];
        }
    }

    async handleInterests() {
        await this.save(() => saveInterests({ interests: this.interests }));
    }

    get roleCards() {
        return this.roles.map((r) => {
            const on = this.isRoles ? this.exploreRoles.includes(r.name) : this.targetRole === r.name;
            return {
                ...r,
                on,
                pressed: String(on),
                className: 'role' + (on ? ' sel' : ''),
                hasSkills: (r.skills || []).length > 0
            };
        });
    }

    get hasRoles() { return this.roles.length > 0; }
    get rolesDisabled() { return this.busy; }

    handleExploreRole(event) {
        const name = event.currentTarget.dataset.name;
        if (this.exploreRoles.includes(name)) {
            this.exploreRoles = this.exploreRoles.filter((r) => r !== name);
        } else {
            this.exploreRoles = [...this.exploreRoles, name];
        }
    }

    async handleFinishFoundation() {
        await this.save(() => finishFoundation({ roles: this.exploreRoles }));
    }

    // ------------------------------------------------------------------ Placement: resume and skills

    get resumeStatus() { return this.resume?.status; }
    get hasResume() { return Boolean(this.resumeStatus); }
    get resumeProcessing() { return this.resumeStatus === 'Processing'; }
    get resumeDone() { return this.resumeStatus === 'Completed'; }
    get resumeFailed() { return this.resumeStatus === 'Failed'; }
    get showUpload() { return !this.resumeProcessing; }
    // Only before a resume is uploaded: after that the student is already past this choice.
    get showSkipHint() { return !this.hasResume && !this.showAddSkill; }
    get uploadTitle() {
        return this.hasResume ? 'Upload a different resume' : 'Upload your resume as a PDF';
    }
    get hasSkills() { return this.skills.length > 0; }
    get skillRows() {
        return this.skills.map((s) => ({
            ...s,
            levelLabel: s.level || 'Level not set',
            pending: s.status === 'Pending Verification',
            verified: s.status === 'Verified' || s.status === 'Partially Verified'
        }));
    }
    get skillsCountLabel() {
        const n = this.skills.length;
        return n === 1 ? '1 skill in your list' : `${n} skills in your list`;
    }
    get categoryOptions() { return this.setup?.categoryOptions || []; }
    get levelOptions() { return this.setup?.levelOptions || []; }
    get addDisabled() {
        return this.busy || !this.newSkill.name.trim() || !this.newSkill.category || !this.newSkill.level;
    }

    async refreshResume() {
        clearTimeout(this.pollTimer);
        try {
            this.resume = await getResumeStatus({ studentId: this.setup.studentId });
            if (this.resumeProcessing && this.pollCount < POLL_LIMIT) {
                this.pollCount++;
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                this.pollTimer = setTimeout(() => this.afterPoll(), POLL_MS);
            }
        } catch (error) {
            this.errorMessage = this.messageOf(error, 'Your resume status could not load.');
        }
    }

    async afterPoll() {
        await this.refreshResume();
        if (!this.resumeProcessing) {
            // The AI's skills are now saved: show them in the list.
            this.skills = await getSkills();
        }
    }

    async handleUploadFinished(event) {
        const files = event.detail.files || [];
        if (!files.length) {
            return;
        }
        this.errorMessage = '';
        try {
            this.pollCount = 0;
            this.resume = await startResumeAnalysis({ studentId: this.setup.studentId, contentDocumentId: files[0].documentId });
            await this.refreshResume();
        } catch (error) {
            this.errorMessage = this.messageOf(error, 'The resume could not be read.');
        }
    }

    handleShowAddSkill() {
        this.showAddSkill = true;
        this.newSkill = { name: '', category: '', level: '' };
    }

    handleCancelSkill() {
        this.showAddSkill = false;
    }

    handleNewSkill(event) {
        this.newSkill = { ...this.newSkill, [event.target.dataset.field]: event.target.value };
    }

    async handleAddSkill() {
        this.busy = true;
        this.errorMessage = '';
        try {
            this.skills = await addSkill({ ...this.newSkill });
            this.showAddSkill = false;
        } catch (error) {
            this.errorMessage = this.messageOf(error, 'The skill could not be added.');
        } finally {
            this.busy = false;
        }
    }

    async handleRemoveSkill(event) {
        this.busy = true;
        this.errorMessage = '';
        try {
            this.skills = await removeSkill({ skillId: event.currentTarget.dataset.id });
        } catch (error) {
            this.errorMessage = this.messageOf(error, 'The skill could not be removed.');
        } finally {
            this.busy = false;
        }
    }

    async handleSkillsDone() {
        await this.save(() => saveSkillsStep());
    }

    // ------------------------------------------------------------------ Placement: coding profiles

    handleGithub(event) {
        this.github = event.target.value;
    }

    async handleCoding() {
        await this.save(() => saveGithub({ username: this.github }));
    }

    // ------------------------------------------------------------------ Placement: readiness test

    get hasTests() { return this.tests.length > 0; }
    get testRows() {
        return this.tests.map((t) => ({
            ...t,
            detail: [t.category, `${t.questions} ${t.questions === 1 ? 'question' : 'questions'}`,
                t.minutes ? `${t.minutes} min` : null].filter(Boolean).join(' · ')
        }));
    }
    get readinessDisabled() { return this.busy || !this.targetRole; }

    handleTargetRole(event) {
        this.targetRole = event.currentTarget.dataset.name;
    }

    async handleFinishPlacement() {
        await this.save(() => finishPlacement({ targetRole: this.targetRole }));
    }

    // ------------------------------------------------------------------ done

    get doneTitle() {
        return `You're all set, ${this.setup?.firstName || ''}`;
    }

    get doneLead() {
        return this.isFoundation
            ? 'Your dashboard shows your foundation areas and the one to work on next. Take the aptitude check to see where you are starting from; you can retake it every semester to track your progress.'
            : 'Take the readiness tests next, starting with the basics. Your readiness score appears after the first test and gets more complete with each one.';
    }

    get doneAction() {
        return this.isFoundation ? 'Take the aptitude check' : 'Start the tests';
    }

    handleDoneAction() {
        this.finish('tests');
    }

    handleDashboard() {
        this.finish('home');
    }

    finish(page) {
        this.dispatchEvent(new CustomEvent('finished', { detail: { page, track: this.track } }));
    }

    // ------------------------------------------------------------------ shared

    async handleBack() {
        if (this.step > 1) {
            this.step--;
            this.showAddSkill = false;
            await this.enterStep();
        }
    }

    // Saves the screen, then moves to the next step.
    async save(call, after) {
        this.busy = true;
        this.errorMessage = '';
        try {
            this.setup = await call();
            if (after) {
                after();
            }
            this.step = Math.min(this.step + 1, this.lastStep);
            this.showAddSkill = false;
            await this.enterStep();
            this.scrollToTop();
        } catch (error) {
            this.errorMessage = this.messageOf(error, 'This step could not be saved. Try again.');
        } finally {
            this.busy = false;
        }
    }

    scrollToTop() {
        const top = this.template.querySelector('.wz');
        if (top && top.getBoundingClientRect().top < 0) {
            window.scrollTo({ top: 0, behavior: 'smooth' });
        }
    }

    messageOf(error, fallback) {
        return error?.body?.message || error?.message || fallback;
    }
}
