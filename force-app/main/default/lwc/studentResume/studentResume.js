import { LightningElement, api } from 'lwc';
import startResumeAnalysis from '@salesforce/apex/ResumeService.startResumeAnalysis';
import getResumeStatus from '@salesforce/apex/ResumeService.getResumeStatus';

const POLL_MS = 4000;
const POLL_LIMIT = 30;

export default class StudentResume extends LightningElement {
    @api studentId;

    resume;
    errorMessage = '';
    pollTimer;
    pollCount = 0;

    acceptedFormats = ['.pdf'];

    connectedCallback() {
        this.refresh();
    }

    disconnectedCallback() {
        clearTimeout(this.pollTimer);
    }

    get isProcessing() {
        return this.resume?.status === 'Processing';
    }

    get hasResult() {
        return this.resume?.status === 'Completed' || this.resume?.status === 'Failed';
    }

    get statusClass() {
        return this.resume?.status === 'Failed' ? 'message error' : 'message';
    }

    get hasSkills() {
        return (this.resume?.extractedSkills || []).length > 0;
    }

    get hasAchievements() {
        return (this.resume?.extractedAchievements || []).length > 0;
    }

    async refresh() {
        try {
            this.resume = await getResumeStatus({ studentId: this.studentId });
            if (this.isProcessing && this.pollCount < POLL_LIMIT) {
                this.pollCount++;
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                this.pollTimer = setTimeout(() => this.refresh(), POLL_MS);
            }
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to load resume status.';
        }
    }

    async handleUploadFinished(event) {
        const files = event.detail.files || [];
        if (!files.length) {
            return;
        }
        this.errorMessage = '';
        try {
            this.resume = await startResumeAnalysis({
                studentId: this.studentId,
                contentDocumentId: files[0].documentId
            });
            this.pollCount = 0;
            this.refresh();
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to analyse the resume.';
        }
    }
}
