
import { LightningElement, api } from 'lwc';

import getActiveAssessments
    from '@salesforce/apex/AssessmentController.getActiveAssessments';

import getAssessmentQuestions
    from '@salesforce/apex/AssessmentController.getAssessmentQuestions';

import saveAssessment
    from '@salesforce/apex/AssessmentController.submitAssessment';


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


    // What the page is doing right now: '' | 'list' | 'starting' | 'submitting'.
    busy = '';

    connectedCallback() {
        this.loadAssessments();
    }

    // Loading shows grey placeholders; button actions show what is happening on the button itself.
    get showListSkeleton() { return this.busy === 'list'; }
    get isStarting() { return this.busy === 'starting'; }
    get startLabel() { return this.isStarting ? 'Starting…' : 'Start test'; }
    get submitLabel() { return this.busy === 'submitting' ? 'Submitting…' : 'Submit test'; }


    async loadAssessments() {
        this.isLoading = true;
        this.busy = 'list';
        this.errorMessage = '';

        try {
            this.assessments = await getActiveAssessments();
            const preselected = this.assessments.find(item => item.assessmentId === this.preselectId);
            if (preselected && !this.selectedAssessmentId) {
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
        return !this.selectedAssessmentId || this.isLoading;
    }


    get disableSubmit() {
        return this.isLoading ||
            this.submissionComplete ||
            this.questions.length === 0 ||
            this.questions.some(q => !q.selectedAnswer);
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
            const data = await getAssessmentQuestions({
                assessmentId: this.selectedAssessmentId
            });

            this.questions = data.map(q => ({
                ...q,
                selectedAnswer: '',
                options: [
                    { label: q.optionA, value: 'A' },
                    { label: q.optionB, value: 'B' },
                    { label: q.optionC, value: 'C' },
                    { label: q.optionD, value: 'D' }
                ]
            }));

            if (this.questions.length === 0) {
                this.errorMessage =
                    'No active questions are available for this assessment.';
                return;
            }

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
    }


    async submitAssessment() {
        this.errorMessage = '';
        this.resultMessage = '';

        if (this.submissionComplete) {
            return;
        }

        const answers = {};

        for (const q of this.questions) {

            if (!q.selectedAnswer) {
                this.errorMessage = 'Please answer every question.';
                return;
            }

            answers[q.questionId] = q.selectedAnswer;
        }

        this.isLoading = true;
        this.busy = 'submitting';

        try {
            const result = await saveAssessment({
                assessmentId: this.selectedAssessmentId,
                submittedAnswers: answers
            });

            this.resultMessage =
                `Assessment submitted successfully! ` +
                `Your score: ${result.marksObtained}/${result.maximumMarks}. ` +
                `Percentage: ${Number(result.percentage).toFixed(2)}%. ` +
                `Correct answers: ${result.correctAnswers}/${result.totalQuestions}.`;

            this.submissionComplete = true;

        } catch (error) {
            this.errorMessage = this.getErrorMessage(error);
        } finally {
            this.isLoading = false;
            this.busy = '';
        }
    }


    getErrorMessage(error) {
        return error?.body?.message ||
            error?.message ||
            'An unexpected error occurred.';
    }

}
