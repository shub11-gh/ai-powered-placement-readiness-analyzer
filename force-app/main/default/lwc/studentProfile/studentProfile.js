import { LightningElement } from 'lwc';
import { peek, remember } from 'c/dataCache';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getProfile from '@salesforce/apex/StudentProfileController.getProfile';
import saveDetails from '@salesforce/apex/StudentProfileController.saveDetails';
import addSkill from '@salesforce/apex/StudentProfileController.addSkill';
import removeSkill from '@salesforce/apex/StudentProfileController.removeSkill';
import addAchievement from '@salesforce/apex/StudentProfileController.addAchievement';
import removeAchievement from '@salesforce/apex/StudentProfileController.removeAchievement';

const CACHE = 'studentProfile';
const STATUS = {
    Verified: { label: 'Verified', pill: 'pr-pill lime' },
    'Partially Verified': { label: 'Partly verified', pill: 'pr-pill sky' },
    Rejected: { label: 'Not accepted', pill: 'pr-pill orange' }
};
const WAITING = { label: 'Waiting for mentor', pill: 'pr-pill' };
const EMPTY_SKILL = { name: '', category: '', level: '' };
const EMPTY_ITEM = { type: '', title: '', organization: '', url: '', description: '', startDate: '', endDate: '' };

const statusOf = (s) => STATUS[s] || WAITING;
const num = (v) => (v === '' || v === null || v === undefined ? null : Number(v));

/** The student's own profile after setup: details, links, target role, skills and achievements. */
export default class StudentProfile extends LightningElement {
    profile;
    form = {};
    loadError = '';
    busy = false;
    // One message per card, so an error shows next to what caused it.
    detailsError = '';
    skillError = '';
    itemError = '';
    showAddSkill = false;
    showAddItem = false;
    newSkill = { ...EMPTY_SKILL };
    newItem = { ...EMPTY_ITEM };
    dirty = false;

    connectedCallback() {
        const saved = peek(CACHE);
        if (saved) {
            this.apply(saved, true);
        }
        this.load();
    }

    async load() {
        try {
            // Typing that started on the remembered copy is never overwritten.
            this.apply(await getProfile(), !this.dirty);
            this.loadError = '';
        } catch (error) {
            this.loadError = this.messageOf(error, 'Your profile could not load. Refresh the page to try again.');
        }
    }

    apply(profile, resetForm) {
        this.profile = profile;
        remember(CACHE, profile);
        if (resetForm) {
            this.form = {
                graduationYear: profile.graduationYear ?? '',
                cgpa: profile.cgpa ?? '',
                backlogs: profile.backlogs ?? 0,
                personalEmail: profile.personalEmail || '',
                linkedin: profile.linkedin || '',
                github: profile.github || '',
                targetRole: profile.targetRole || ''
            };
            this.dirty = false;
        }
    }

    get isLoading() { return !this.profile && !this.loadError; }

    // ------------------------------------------------------------------ details

    get mentorLabel() { return this.profile.mentorName || 'Not assigned yet'; }
    get hasCgpa() { return Boolean(this.profile.cgpaStatus); }
    get cgpaStatus() { return statusOf(this.profile.cgpaStatus); }
    get cgpaNotes() { return this.profile.cgpaNotes; }
    get showRole() { return !this.profile.foundation; }
    get noRole() { return !this.form.targetRole; }
    get roleOptions() {
        return this.profile.roleOptions.map((value) => ({ value, selected: value === this.form.targetRole }));
    }
    get saveDisabled() { return this.busy || !this.dirty; }

    handleField(event) {
        this.form = { ...this.form, [event.target.dataset.field]: event.target.value };
        this.dirty = true;
    }

    async handleSave() {
        this.detailsError = '';
        const f = this.form;
        await this.run(
            () => saveDetails({
                graduationYear: num(f.graduationYear),
                cgpa: num(f.cgpa),
                backlogs: num(f.backlogs),
                personalEmail: f.personalEmail,
                linkedin: f.linkedin,
                github: f.github,
                targetRole: f.targetRole || null
            }),
            { resetForm: true, done: 'Your profile is saved.', errorField: 'detailsError' }
        );
    }

    // ------------------------------------------------------------------ skills

    get skillRows() {
        return (this.profile.skills || []).map((s) => ({ ...s, st: statusOf(s.status), levelLabel: s.level || 'Level not set' }));
    }
    get hasSkills() { return this.skillRows.length > 0; }
    get categoryOptions() { return this.profile.categoryOptions || []; }
    get levelOptions() { return this.profile.levelOptions || []; }
    get addSkillDisabled() {
        const n = this.newSkill;
        return this.busy || !n.name.trim() || !n.category || !n.level;
    }

    handleShowSkill() {
        this.newSkill = { ...EMPTY_SKILL };
        this.skillError = '';
        this.showAddSkill = true;
    }

    handleCancelSkill() {
        this.skillError = '';
        this.showAddSkill = false;
    }

    handleSkillField(event) {
        this.newSkill = { ...this.newSkill, [event.target.dataset.field]: event.target.value };
    }

    async handleAddSkill() {
        this.skillError = '';
        if (await this.run(() => addSkill({ ...this.newSkill }), { done: 'Skill added. Your mentor will check it.', errorField: 'skillError' })) {
            this.showAddSkill = false;
        }
    }

    async handleRemoveSkill(event) {
        this.skillError = '';
        const skillId = event.currentTarget.dataset.id;
        await this.run(() => removeSkill({ skillId }), { done: 'Skill removed.', errorField: 'skillError' });
    }

    // ------------------------------------------------------------------ projects, internships, certifications

    get itemRows() {
        return (this.profile.achievements || []).map((a) => ({
            ...a,
            st: statusOf(a.status),
            detail: [a.type, a.organization, this.period(a)].filter(Boolean).join(' · ')
        }));
    }
    get hasItems() { return this.itemRows.length > 0; }
    get typeOptions() { return this.profile.typeOptions || []; }
    get organizationLabel() { return this.newItem.type === 'Project' ? 'Organization (optional)' : 'Organization'; }
    get addItemDisabled() { return this.busy || !this.newItem.type || !this.newItem.title.trim(); }

    period(a) {
        const show = (d) => new Date(d + 'T00:00:00').toLocaleDateString(undefined, { month: 'short', year: 'numeric' });
        if (a.startDate && a.endDate) {
            const from = show(a.startDate);
            const to = show(a.endDate);
            return from === to ? from : `${from} to ${to}`;
        }
        return a.startDate ? `Since ${show(a.startDate)}` : a.endDate ? show(a.endDate) : '';
    }

    handleShowItem() {
        this.newItem = { ...EMPTY_ITEM };
        this.itemError = '';
        this.showAddItem = true;
    }

    handleCancelItem() {
        this.itemError = '';
        this.showAddItem = false;
    }

    handleItemField(event) {
        this.newItem = { ...this.newItem, [event.target.dataset.field]: event.target.value };
    }

    async handleAddItem() {
        this.itemError = '';
        const n = this.newItem;
        const saved = await this.run(
            () => addAchievement({ ...n, startDate: n.startDate || null, endDate: n.endDate || null }),
            { done: 'Added. Your mentor will check it.', errorField: 'itemError' }
        );
        if (saved) {
            this.showAddItem = false;
        }
    }

    async handleRemoveItem(event) {
        this.itemError = '';
        const achievementId = event.currentTarget.dataset.id;
        await this.run(() => removeAchievement({ achievementId }), { done: 'Removed.', errorField: 'itemError' });
    }

    // ------------------------------------------------------------------ shared

    // Adding a skill never throws away unsaved typing in the details form.
    async run(call, { resetForm = false, done, errorField }) {
        this.busy = true;
        try {
            this.apply(await call(), resetForm || !this.dirty);
            this.dispatchEvent(new ShowToastEvent({ title: done, variant: 'success' }));
            return true;
        } catch (error) {
            this[errorField] = this.messageOf(error, 'That could not be saved. Try again.');
            return false;
        } finally {
            this.busy = false;
        }
    }

    messageOf(error, fallback) {
        return error?.body?.message || error?.message || fallback;
    }
}
