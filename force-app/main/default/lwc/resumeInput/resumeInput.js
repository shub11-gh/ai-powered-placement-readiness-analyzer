import { LightningElement, api } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import PDF_READER from '@salesforce/resourceUrl/PdfReader';
import prepareText from '@salesforce/apex/ResumeService.prepareText';
import startResumeAnalysis from '@salesforce/apex/ResumeService.startResumeAnalysis';

const MAX_BYTES = 4 * 1024 * 1024;
const MAX_PAGES = 10;
const NO_TEXT = 'No text was found in this PDF. If it is a scan or a picture, paste the text of your resume below.';

/**
 * Resume picker used by the Resume page and the setup wizard. The PDF is read here, in the
 * browser, and is never uploaded. The student sees the text with personal details removed and
 * decides whether to send it. Fires "started" with the new resume status once it is sent.
 */
export default class ResumeInput extends LightningElement {
    @api studentId;
    @api heading = 'Upload your resume as a PDF';

    // '' | 'reading' | 'cleaning' | 'sending'
    busy = '';
    errorMessage = '';
    text = '';
    // pick: choose a PDF | paste: type or paste the text | check: review the cleaned text
    mode = 'pick';

    // A textarea has no value attribute in a template, so its text is set here.
    renderedCallback() {
        const box = this.template.querySelector('textarea');
        if (box && box.value !== this.text) {
            box.value = this.text;
        }
    }

    get isPick() { return this.mode === 'pick'; }
    get isPaste() { return this.mode === 'paste'; }
    get isCheck() { return this.mode === 'check'; }
    get isBusy() { return Boolean(this.busy); }
    get chooseLabel() { return this.busy === 'reading' || this.busy === 'cleaning' ? 'Reading…' : 'Choose PDF'; }
    get cleanLabel() { return this.busy === 'cleaning' ? 'Checking…' : 'Continue'; }
    get sendLabel() { return this.busy === 'sending' ? 'Sending…' : 'Send to AI'; }
    get cannotContinue() { return this.isBusy || !this.text.trim(); }

    handleChoose() {
        this.template.querySelector('input[type="file"]').click();
    }

    async handleFile(event) {
        const input = event.target;
        const file = input.files && input.files[0];
        if (!file) {
            return;
        }
        this.errorMessage = '';
        if (!/\.pdf$/i.test(file.name)) {
            this.errorMessage = 'Please choose a PDF file.';
        } else if (file.size > MAX_BYTES) {
            this.errorMessage = 'The resume is larger than 4 MB. Please choose a smaller PDF.';
        } else {
            await this.readFile(file);
        }
        // The same file can be chosen again after an error.
        input.value = '';
    }

    async readFile(file) {
        this.busy = 'reading';
        let raw = '';
        try {
            raw = await this.extractText(await file.arrayBuffer());
        } catch (error) {
            this.failReading('This PDF could not be read here. Paste the text of your resume below instead.');
            return;
        }
        if (raw.replace(/\s/g, '').length < 80) {
            this.failReading(NO_TEXT);
            return;
        }
        this.text = raw;
        await this.clean();
    }

    failReading(message) {
        this.busy = '';
        this.text = '';
        this.mode = 'paste';
        this.errorMessage = message;
    }

    async extractText(buffer) {
        // The worker file is loaded first: PDF.js then runs on the page itself and needs no
        // web worker, which the site's security settings do not allow.
        await loadScript(this, PDF_READER + '/pdf.worker.min.js');
        await loadScript(this, PDF_READER + '/pdf.min.js');
        const task = window.pdfjsLib.getDocument({
            data: new Uint8Array(buffer),
            // Never build code from a font inside the file.
            isEvalSupported: false,
            disableFontFace: true
        });
        const pdf = await task.promise;
        const pages = [];
        for (let n = 1; n <= Math.min(pdf.numPages, MAX_PAGES); n++) {
            // One page at a time keeps memory low on phones.
            // eslint-disable-next-line no-await-in-loop
            const page = await pdf.getPage(n);
            // eslint-disable-next-line no-await-in-loop
            const content = await page.getTextContent();
            pages.push(content.items.map((i) => (i.str || '') + (i.hasEOL ? '\n' : '')).join(''));
        }
        await task.destroy();
        return pages.join('\n').replace(/[ \t]+/g, ' ').replace(/\n{3,}/g, '\n\n').trim();
    }

    handlePasteInstead() {
        this.errorMessage = '';
        this.text = '';
        this.mode = 'paste';
    }

    handleText(event) {
        this.text = event.target.value;
    }

    handleBack() {
        this.errorMessage = '';
        this.text = '';
        this.mode = 'pick';
    }

    async clean() {
        this.busy = 'cleaning';
        this.errorMessage = '';
        try {
            this.text = await prepareText({ studentId: this.studentId, text: this.text });
            this.mode = 'check';
        } catch (error) {
            if (this.isPick) {
                this.mode = 'paste';
            }
            this.errorMessage = this.messageOf(error, 'The resume text could not be checked.');
        } finally {
            this.busy = '';
        }
    }

    async handleSend() {
        this.busy = 'sending';
        this.errorMessage = '';
        try {
            const status = await startResumeAnalysis({ studentId: this.studentId, text: this.text });
            this.text = '';
            this.mode = 'pick';
            this.dispatchEvent(new CustomEvent('started', { detail: status }));
        } catch (error) {
            this.errorMessage = this.messageOf(error, 'The resume could not be sent.');
        } finally {
            this.busy = '';
        }
    }

    messageOf(error, fallback) {
        return error?.body?.message || fallback;
    }
}
