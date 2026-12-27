
import { LightningElement, api } from 'lwc';

import getActiveAssessments
    from '@salesforce/apex/AssessmentController.getActiveAssessments';

import startAttempt
    from '@salesforce/apex/AssessmentController.startAssessment';

import saveAssessment
    from '@salesforce/apex/AssessmentController.submitAssessment';


// Answers in an unfinished test survive a page refresh in the same tab.
const STORE = 'placeready-test-';

function shuffle(list) {
    const out = [...list];
    for (let i = out.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1));
        [out[i], out[j]] = [out[j], out[i]];
    }
    return out;
}

export default class StudentAssessment extends LightningElement {

    // A test chosen elsewhere (the Foundation aptitude card): selected when the page opens.
    @api preselectId;

    assessments = [];
    questions = [];

    selectedAssessmentId = '';
    selectedAssessmentName = '';

    isLoading = false;
    errorMessage = '';
    resultMessage = '';

    assessmentStarted = false;
    submissionComplete = false;

    attemptId;
    deadline = 0;
    secondsLeft = 0;
    timer;
    preselectDone = false;
    // Set after a first click on Submit with questions still open.
    confirmingSubmit = false;

    // What the page is doing right now: '' | 'list' | 'starting' | 'submitting'.
    busy = '';

    connectedCallback() {
        this.loadAssessments();
    }

    disconnectedCallback() {
        clearInterval(this.timer);
    }

    // Loading shows grey placeholders; button actions show what is happening on the button itself.
    get showListSkeleton() { return this.busy === 'list'; }
    get isStarting() { return this.busy === 'starting'; }
    get startLabel() {
        if (this.isStarting) return 'Starting…';
        return this.selected?.inProgress ? 'Continue test' : 'Start test';
    }
    get submitLabel() {
        if (this.busy === 'submitting') return 'Submitting…';
        return this.confirmingSubmit ? 'Submit anyway' : 'Submit test';
    }

    get selected() {
        return this.assessments.find((a) => a.assessmentId === this.selectedAssessmentId);
    }

    // What the student should know before starting: time, attempts and what an attempt means.
    get startNote() {
        const t = this.selected;
        if (!t) return '';
        if (t.inProgress) return 'You have this test open. The clock is still running.';
        if (!t.attemptsLeft) {
            const day = t.nextAttemptOn
                ? new Date(t.nextAttemptOn + 'T00:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'long' }) : 'later';
            return `You have used all ${t.maxAttempts} attempts. You can take this test again from ${day}.`;
        }
        return `${t.durationMinutes} minutes. ${t.attemptsLeft} of ${t.maxAttempts} attempts left in any ${t.windowDays} days. `
            + 'Once you start, the clock keeps running and the attempt counts, even if you leave.';
    }

    get unanswered() {
        return this.questions.filter((q) => !q.selectedAnswer).length;
    }

    get confirmText() {
        const n = this.unanswered;
        return this.confirmingSubmit && n
            ? `${n} ${n === 1 ? 'question is' : 'questions are'} not answered and will count as wrong.` : '';
    }

    get timeLabel() {
        const s = this.secondsLeft;
        return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
    }

    get timerClass() {
        return 'pr-pill timer' + (this.secondsLeft <= 60 ? ' orange' : ' teal');
    }


    async loadAssessments() {
        this.isLoading = true;
        this.busy = 'list';
        this.errorMessage = '';

        try {
            this.assessments = await getActiveAssessments();
            const preselected = this.assessments.find(item => item.assessmentId === this.preselectId);
            if (preselected && !this.selectedAssessmentId && !this.preselectDone) {
                this.selectedAssessmentId = preselected.assessmentId;
                this.selectedAssessmentName = preselected.assessmentName;
            }
        } catch (error) {
            this.errorMessage = this.getErrorMessage(error);
        } finally {
            this.isLoading = false;
            this.busy = '';
        }
    }


    get assessmentOptions() {
        return this.assessments.map(item => ({
            label: item.assessmentName,
            value: item.assessmentId
        }));
    }


    get disableStart() {
        return this.isLoading || !this.selected || (!this.selected.inProgress && !this.selected.attemptsLeft);
    }


    get disableSubmit() {
        return this.isLoading ||
            this.submissionComplete ||
            this.questions.length === 0 ||
            this.unanswered === this.questions.length;
    }


    get showAssessmentSelection() {
        return !this.assessmentStarted;
    }


    get showQuestions() {
        return this.assessmentStarted;
    }


    get questionCount() {
        return this.questions.length;
    }


    handleAssessmentChange(event) {
        this.selectedAssessmentId = event.detail.value;

        const selected = this.assessments.find(
            item => item.assessmentId === this.selectedAssessmentId
        );

        this.selectedAssessmentName = selected
            ? selected.assessmentName
            : '';

        this.questions = [];
        this.assessmentStarted = false;
        this.submissionComplete = false;
        this.resultMessage = '';
        this.errorMessage = '';
    }


    async startAssessment() {
        this.isLoading = true;
        this.busy = 'starting';
        this.errorMessage = '';
        this.resultMessage = '';
        this.submissionComplete = false;

        try {
            const paper = await startAttempt({ assessmentId: this.selectedAssessmentId });
            const saved = this.readAnswers(paper.attemptId);

            this.attemptId = paper.attemptId;
            this.questions = shuffle(paper.questions).map((q, i) => ({
                ...q,
                number: i + 1,
                marksLabel: Number(q.marks) === 1 ? '1 mark' : `${q.marks} marks`,
                selectedAnswer: saved[q.questionId] || '',
                options: [
                    { label: q.optionA, value: 'A' },
                    { label: q.optionB, value: 'B' },
                    { label: q.optionC, value: 'C' },
                    { label: q.optionD, value: 'D' }
                ]
            }));
            this.confirmingSubmit = false;
            this.retried = false;
            this.startTimer(paper.secondsLeft);
            this.assessmentStarted = true;

        } catch (error) {
            this.errorMessage = this.getErrorMessage(error);
        } finally {
            this.isLoading = false;
            this.busy = '';
        }
    }


    handleAnswerChange(event) {
        const questionId = event.target.dataset.questionId;
        const selectedAnswer = event.detail.value;

        this.questions = this.questions.map(q =>
            q.questionId === questionId
                ? { ...q, selectedAnswer }
                : q
        );
        this.confirmingSubmit = false;
        this.saveAnswers();
    }

    // ------------------------------------------------------------------ clock

    // Counts down to a fixed moment, so a sleeping tab shows the right time when it wakes.
    // The server has the final say: it refuses answers that arrive after the time has ended.
    startTimer(seconds) {
        clearInterval(this.timer);
        this.deadline = Date.now() + seconds * 1000;
        this.tick();
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.timer = setInterval(() => this.tick(), 1000);
    }

    tick() {
        this.secondsLeft = Math.max(0, Math.ceil((this.deadline - Date.now()) / 1000));
        if (this.secondsLeft === 0) {
            clearInterval(this.timer);
            if (!this.submissionComplete && this.busy !== 'submitting') {
                this.sendAnswers(true);
            }
        }
    }

    readAnswers(attemptId) {
        try {
            return JSON.parse(sessionStorage.getItem(STORE + attemptId)) || {};
        } catch (e) {
            return {};
        }
    }

    saveAnswers() {
        try {
            sessionStorage.setItem(STORE + this.attemptId, JSON.stringify(this.collectAnswers()));
        } catch (e) { /* storage is off: a refresh loses the answers, nothing else */ }
    }

    collectAnswers() {
        const answers = {};
        this.questions.forEach((q) => {
            if (q.selectedAnswer) {
                answers[q.questionId] = q.selectedAnswer;
            }
        });
        return answers;
    }


    submitAssessment() {
        if (this.unanswered && !this.confirmingSubmit) {
            this.confirmingSubmit = true;
            return;
        }
        this.sendAnswers(false);
    }

    async sendAnswers(timeUp) {
        if (this.submissionComplete) {
            return;
        }
        this.errorMessage = '';
        this.resultMessage = '';
        this.isLoading = true;
        this.busy = 'submitting';

        try {
            const result = await saveAssessment({
                attemptId: this.attemptId,
                submittedAnswers: this.collectAnswers()
            });
            const left = result.attemptsLeft;
            this.resultMessage =
                (timeUp ? 'Time is up, so your answers were handed in. ' : '') +
                `You scored ${result.marksObtained} out of ${result.maximumMarks} ` +
                `(${Math.round(Number(result.percentage))}%), with ${result.correctAnswers} of ` +
                `${result.totalQuestions} answers correct. ` +
                (left ? `${left} ${left === 1 ? 'attempt' : 'attempts'} left for this test.` : 'No attempts left for this test for now.');
            this.submissionComplete = true;
            this.confirmingSubmit = false;
            clearInterval(this.timer);
            try {
                sessionStorage.removeItem(STORE + this.attemptId);
            } catch (e) { /* nothing was stored */ }
        } catch (error) {
            this.errorMessage = this.getErrorMessage(error);
            if (timeUp && !this.retried) {
                // One more try: the server still accepts answers for a minute after the end.
                this.retried = true;
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => this.sendAnswers(true), 5000);
            }
        } finally {
            this.isLoading = false;
            this.busy = '';
        }
    }

    // Time ran out and the answers could not be handed in: the only way on is back to the list.
    get isStuck() {
        return this.assessmentStarted && !this.submissionComplete && this.secondsLeft === 0 && !this.isLoading;
    }

    get showTimer() { return !this.submissionComplete; }
    get showSubmit() { return !this.showBack; }
    get showBack() { return this.submissionComplete || this.isStuck; }

    // Back to the list, with fresh attempt counts.
    async handleAnotherTest() {
        clearInterval(this.timer);
        this.assessmentStarted = false;
        this.submissionComplete = false;
        this.questions = [];
        this.resultMessage = '';
        this.selectedAssessmentId = '';
        this.selectedAssessmentName = '';
        this.preselectDone = true;
        await this.loadAssessments();
    }


    getErrorMessage(error) {
        return error?.body?.message ||
            error?.message ||
            'An unexpected error occurred.';
    }

}
