
import { peek, remember } from 'c/dataCache';
import { LightningElement } from 'lwc';
import getDashboard from
    '@salesforce/apex/CoordinatorDashboardController.getDashboard';

const BANDS = ['Ready', 'Almost Ready', 'Developing', 'At Risk', 'Provisional', 'Not Assessed', 'Foundation'];
const BAND_CLASSES = {
    Ready: 'ready',
    'Almost Ready': 'almost',
    Developing: 'developing',
    'At Risk': 'improvement',
    Provisional: 'provisional',
    'Not Assessed': 'neutral',
    Foundation: 'foundation'
};

// One CSV cell: quoted when needed, and a leading = + - @ is neutralised so Excel never runs it as a formula.
function csvCell(value) {
    let text = value === null || value === undefined ? '' : String(value);
    if (/^[=+\-@\t\r]/.test(text)) {
        text = "'" + text;
    }
    return /[",\r\n]/.test(text) ? '"' + text.replace(/"/g, '""') + '"' : text;
}

export default class CoordinatorDashboard extends LightningElement {

    dashboard;
    error;
    isLoading = true;

    searchTerm = '';
    selectedBranch = 'All';
    selectedStatus = 'All';

    // Loaded fresh each time the page opens, so changes made since are already counted.
    connectedCallback() {
        this.dashboard = peek('coordinatorDashboard');
        this.isLoading = !this.dashboard;
        this.load();
    }

    // With figures already on screen, the refresh happens quietly in the background.
    async load() {
        if (!this.dashboard) {
            this.isLoading = true;
        }
        try {
            this.dashboard = await getDashboard();
            remember('coordinatorDashboard', this.dashboard);
            this.error = undefined;
        } catch (error) {
            // Show the problem instead of numbers that may be out of date.
            this.error = this.reduceError(error);
            this.dashboard = undefined;
        } finally {
            this.isLoading = false;
        }
    }

    // Notes under the four cards, from the same counts the band chart uses.
    get notAssessedNote() {
        const n = this.dashboard?.notAssessedStudents || 0;
        const p = this.dashboard?.bandCounts?.Provisional || 0;
        const notes = [n ? `${n} not assessed` : '', p ? `${p} provisional` : ''].filter(Boolean);
        return notes.length ? `${notes.join(', ')}.` : 'Everyone has a score.';
    }

    get atRiskNote() {
        const n = this.dashboard?.bandCounts?.['At Risk'] || 0;
        return `${n} of them At Risk.`;
    }

    get readyNote() {
        const n = this.dashboard?.bandCounts?.Ready || 0;
        return `${n} of them Ready (80+).`;
    }

    handleGo(event) {
        this.dispatchEvent(new CustomEvent('navigate', { detail: { page: event.currentTarget.dataset.page } }));
    }

    get branchOptions() {
        const branches = new Set(
            (this.dashboard?.students || [])
                .map(student => student.branch)
                .filter(Boolean)
        );

        return [
            { label: 'All Branches', value: 'All' },
            ...[...branches].sort().map(branch => ({
                label: branch,
                value: branch
            }))
        ];
    }

    get statusOptions() {
        return [
            { label: 'All Students', value: 'All' },
            ...BANDS.map((band) => ({ label: band, value: band }))
        ];
    }

    get hasHeatmap() {
        return (this.dashboard?.heatmap || []).length > 0;
    }

    get heatRows() {
        return (this.dashboard?.heatmap || []).map((row) => ({
            ...row,
            cells: (row.values || []).map((v, i) => {
                let level = 'none';
                if (v !== null && v !== undefined) {
                    level = v >= 75 ? 'high' : v >= 60 ? 'mid' : v >= 45 ? 'low' : 'critical';
                }
                return {
                    cellKey: `${row.branch}-${i}`,
                    label: v === null || v === undefined ? '--' : v,
                    cellClass: 'heat ' + level
                };
            })
        }));
    }

    get visibleBandSegments() {
        return this.bandSegments.filter((seg) => seg.hasCount);
    }

    get bandSegments() {
        const counts = this.dashboard?.bandCounts || {};
        const total = this.dashboard?.totalStudents || 0;
        return BANDS.map((band) => {
            const count = counts[band] || 0;
            const pct = total ? (count / total) * 100 : 0;
            return {
                band,
                count,
                hasCount: count > 0,
                segmentClass: 'band-segment ' + BAND_CLASSES[band],
                segmentStyle: `width:${pct}%`,
                legendClass: 'legend-dot ' + BAND_CLASSES[band]
            };
        });
    }

    get filteredStudents() {
        const students = this.dashboard?.students || [];
        const search = this.searchTerm.toLowerCase().trim();

        return students
            .filter(student => {
                const matchesSearch =
                    !search ||
                    (student.studentName || '').toLowerCase().includes(search) ||
                    (student.usn || '').toLowerCase().includes(search);

                const matchesBranch =
                    this.selectedBranch === 'All' ||
                    student.branch === this.selectedBranch;

                const matchesStatus =
                    this.selectedStatus === 'All' ||
                    student.readinessStatus === this.selectedStatus;

                return matchesSearch && matchesBranch && matchesStatus;
            })
            .map(student => ({
                ...student,
                scoreLabel: student.readinessScore === null || student.readinessScore === undefined
                    ? '--'
                    : student.readinessScore,
                statusLabel: student.readinessStatus,
                statusClass: 'status-badge ' + (BAND_CLASSES[student.readinessStatus] || 'neutral')
            }));
    }

    get hasStudents() {
        return this.filteredStudents.length > 0;
    }

    handleSearch(event) {
        this.searchTerm = event.target.value || '';
    }

    handleBranchChange(event) {
        this.selectedBranch = event.detail.value;
    }

    handleStatusChange(event) {
        this.selectedStatus = event.detail.value;
    }

    // Downloads the students currently shown (after search and filters) as a CSV file that Excel opens.
    handleExportCsv() {
        const header = ['Student', 'USN', 'Branch', 'CGPA', 'Target role', 'Readiness score', 'Band'];
        const rows = this.filteredStudents.map((s) => [
            s.studentName, s.usn, s.branch, s.cgpa, s.targetRole,
            s.readinessScore === null || s.readinessScore === undefined ? '' : s.readinessScore, s.statusLabel
        ]);
        const csv = [header, ...rows].map((r) => r.map(csvCell).join(',')).join('\r\n');
        const stamp = new Date().toISOString().slice(0, 10);
        const link = document.createElement('a');
        // The byte-order mark makes Excel read names with accents correctly.
        link.href = 'data:text/csv;charset=utf-8,' + encodeURIComponent('\uFEFF' + csv);
        link.download = `PlaceReady students ${stamp}.csv`;
        link.style.display = 'none';
        this.template.querySelector('.export').appendChild(link);
        link.click();
        link.remove();
    }

    // Opens the browser's print window: choose "Save as PDF" there for a PDF of this report.
    handlePrint() {
        let saved;
        try {
            saved = document.documentElement.style.overflow;
            document.documentElement.style.overflow = '';
        } catch (e) {
            saved = undefined;
        }
        window.print();
        try {
            if (saved !== undefined) {
                document.documentElement.style.overflow = saved;
            }
        } catch (e) {
            // Nothing to restore.
        }
    }

    // First visit: grey placeholders; a refresh with figures already on screen: the refresh arrow turns.
    get showSkeleton() { return this.isLoading && !this.dashboard; }
    get refreshClass() { return this.isRefreshing ? 'pr-circ spinning' : 'pr-circ'; }
    get isRefreshing() { return this.isLoading && Boolean(this.dashboard); }

    async handleRefresh() {
        this.isLoading = true;
        await this.load();
    }

    reduceError(error) {
        if (Array.isArray(error.body)) {
            return error.body.map(item => item.message).join(', ');
        }

        return error.body?.message || error.message ||
            'An unexpected error occurred.';
    }
}
