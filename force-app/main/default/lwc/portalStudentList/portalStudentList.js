import { LightningElement, api } from 'lwc';
import { peek, remember } from 'c/dataCache';
import listStudents from '@salesforce/apex/PortalController.listStudents';

const BAND_PILLS = { Ready: 'lime', 'Almost Ready': 'sky', Developing: 'orange', 'At Risk': 'orange', Foundation: 'teal' };
const BANDS = ['All', 'At Risk', 'Developing', 'Almost Ready', 'Ready', 'Provisional', 'Not Assessed', 'Foundation'];

const backlogText = (n) => (n > 0 ? `${n} active ${Number(n) === 1 ? 'backlog' : 'backlogs'}` : '');

export default class PortalStudentList extends LightningElement {
    // all (coordinator) | mentees (mentor). The server enforces this too.
    @api scope = 'mentees';

    students = [];
    searchText = '';
    bandFilter = 'All';
    errorMessage = '';
    // loading | idle
    state = 'loading';

    connectedCallback() {
        this.load();
    }

    async load() {
        if (!this.students || !this.students.length) {
            this.students = peek('studentList') || this.students;
        }
        this.state = this.students && this.students.length ? 'idle' : 'loading';
        this.errorMessage = '';
        try {
            this.students = await listStudents();
            remember('studentList', this.students);
        } catch (error) {
            this.errorMessage = error?.body?.message || 'Students could not be loaded.';
        } finally {
            this.state = 'idle';
        }
    }

    get isLoading() {
        return this.state === 'loading';
    }

    get heading() {
        return this.scope === 'all' ? 'Students' : 'Mentees';
    }

    get intro() {
        return 'Select a student for a short summary of their score, weakest areas and progress.';
    }

    get showMentorColumn() {
        return this.scope === 'all';
    }

    get bandOptions() {
        return BANDS.map((b) => ({ value: b, label: b, className: 'pr-chip' + (b === this.bandFilter ? ' on' : '') }));
    }

    get rows() {
        const q = this.searchText.trim().toLowerCase();
        return this.students
            .filter((s) => this.bandFilter === 'All' || s.band === this.bandFilter)
            .filter((s) => !q || [s.name, s.usn, s.branch, s.role, s.mentorName]
                .some((v) => (v || '').toLowerCase().includes(q)))
            .map((s, i) => ({
                ...s,
                initials: (s.name || '?').split(' ').map((p) => p.charAt(0)).join('').slice(0, 2).toUpperCase(),
                avatarClass: 'pr-avatar sm c' + ((i % 5) + 1),
                scoreLabel: s.score === null || s.score === undefined ? '--' : Math.round(s.score),
                ringStyle: `--p:${Number(s.score || 0)}`,
                bandClass: 'pr-pill band ' + (BAND_PILLS[s.band] || ''),
                backlogLabel: backlogText(s.backlogs),
                mentorLabel: s.mentorName || 'No Mentor Assigned'
            }));
    }

    get hasRows() {
        return this.rows.length > 0;
    }

    get showEmpty() {
        return !this.isLoading && !this.errorMessage && !this.hasRows;
    }

    get countLabel() {
        return `${this.rows.length} of ${this.students.length}`;
    }

    get emptyMessage() {
        if (this.students.length === 0) {
            return this.scope === 'all'
                ? 'No student profiles yet.'
                : 'No students are assigned to you yet.';
        }
        return 'No students match this search.';
    }

    handleSearch(event) {
        this.searchText = event.target.value || '';
    }

    handleBand(event) {
        this.bandFilter = event.currentTarget.dataset.band;
    }

    handleOpen(event) {
        this.dispatchEvent(new CustomEvent('openstudent', { detail: { studentId: event.currentTarget.dataset.id } }));
    }
}
