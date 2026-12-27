import { keepTitle, releaseTitle } from 'c/tabTitle';
import { LightningElement } from 'lwc';
import { forgetAll } from 'c/dataCache';
import { saveChoice, savedChoice, shouldBeDark, watchDevice } from 'c/themeService';
import { loadStyle } from 'lightning/platformResourceLoader';
import PORTAL_FONT from '@salesforce/resourceUrl/PortalFont';
import getContext from '@salesforce/apex/PortalController.getContext';
import getCounts from '@salesforce/apex/PortalController.getCounts';
import getSetup from '@salesforce/apex/SetupWizardController.getSetup';
import basePath from '@salesforce/community/basePath';

// Menu for each role. The first page is where that role lands.
const MENUS = {
    student: [
        { page: 'home', label: 'Dashboard', icon: 'utility:apps' },
        { page: 'tests', label: 'Tests', icon: 'utility:edit_form' },
        { page: 'actions', label: 'Action plan', icon: 'utility:task' },
        { page: 'plan', label: 'Career plan', icon: 'utility:trending' },
        { page: 'resume', label: 'Resume', icon: 'utility:file' },
        { page: 'profile', label: 'My profile', icon: 'utility:user' }
    ],
    // Foundation track: no readiness score yet, so no action plan or career plan.
    foundation: [
        { page: 'home', label: 'Dashboard', icon: 'utility:apps' },
        { page: 'tests', label: 'Tests', icon: 'utility:edit_form' },
        { page: 'resume', label: 'Resume', icon: 'utility:file' },
        { page: 'profile', label: 'My profile', icon: 'utility:user' }
    ],
    mentor: [
        { page: 'm-overview', label: 'Overview', icon: 'utility:apps' },
        { page: 'students', label: 'Students', icon: 'utility:groups' },
        { page: 'm-verify', label: 'Verify', icon: 'utility:shield', badge: 'queueCount' },
        { page: 'm-plans', label: 'Plan reviews', icon: 'utility:favorite', badge: 'planCount' }
    ],
    coordinator: [
        { page: 'cohort', label: 'Overview', icon: 'utility:chart' },
        { page: 'students', label: 'Students', icon: 'utility:people' }
    ]
};

// Tab title of each role's landing page.
const DASHBOARD_NAMES = { student: 'Student', mentor: 'Mentor', coordinator: 'Coordinator' };

const ROLE_LABELS = { student: 'Student', mentor: 'Mentor', coordinator: 'Placement Coordinator' };

export default class PlacementPortal extends LightningElement {
    context;
    errorMessage = '';
    activeRole;
    activePage;
    snapshotId;
    // Page to go back to when a snapshot is closed.
    returnPage;
    // Students: the first-login setup state (null until checked). Staff never see setup.
    setup;
    setupChecked = false;
    // A test to open straight away on the Tests page (from the Foundation aptitude card).
    testToOpen;

    // The page scrolls normally (one scrollbar). The side menu sticks just below Salesforce's
    // header: its offset is measured once, where the portal starts on the screen.
    stickyTop = 0;
    confirmingSignOut = false;
    isDark = false;
    hasThemeChoice = false;
    menuOpen = false;
    signingOut = false;
    measured = false;

    connectedCallback() {
        // Follow the device's light/dark setting unless this browser has a saved choice.
        this.hasThemeChoice = Boolean(savedChoice());
        this.isDark = shouldBeDark();
        this.applyTheme();
        this.stopWatching = watchDevice((dark) => {
            if (!this.hasThemeChoice) {
                this.isDark = dark;
                this.applyTheme();
            }
        });
        // The portal font ships as a static resource; if it fails to load, the fallback fonts are used.
        loadStyle(this, PORTAL_FONT + '/font.css').catch(() => {});
        this.loadContext();
        this.onResize = () => this.measure();
        window.addEventListener('resize', this.onResize);
        // On the site the portal fills the window and scrolls inside itself, so the page behind it must not scroll.
        if (this.inSite) {
            try { document.documentElement.style.overflow = 'hidden'; } catch (e) { /* not allowed: harmless */ }
        }
    }

    disconnectedCallback() {
        releaseTitle();
        this.lastTitle = '';
        window.removeEventListener('resize', this.onResize);
        if (this.stopWatching) {
            this.stopWatching();
        }
        if (this.inSite) {
            try { document.documentElement.style.overflow = ''; } catch (e) { /* not allowed: harmless */ }
        }
    }

    // True on the Experience Cloud site; false inside the Salesforce app, where Salesforce's own header stays.
    get inSite() { return Boolean(basePath); }
    get appClass() { return this.inSite ? 'app site' : 'app'; }
    get setupClass() { return this.inSite ? 'app setup-app site' : 'app setup-app'; }

    renderedCallback() {
        this.updateTitle();
        if (!this.measured && this.template.querySelector('.app')) {
            this.measured = true;
            this.measure();
        }
    }

    measure() {
        const app = this.template.querySelector('.app');
        if (!app) {
            return;
        }
        // Where the portal sits when the page is scrolled to the top = height of Salesforce's header.
        const top = app.getBoundingClientRect().top + (window.scrollY || 0);
        this.stickyTop = Math.max(0, Math.min(160, Math.round(top)));
    }

    async loadContext() {
        try {
            const data = await getContext();
            this.context = { ...data };
            this.errorMessage = '';
            // Menu badges load alongside the setup check instead of after it.
            if ((data.roles || []).includes('mentor')) {
                this.refreshCounts();
            }
            if ((data.roles || []).includes('student')) {
                await this.loadSetup();
            } else {
                this.setupChecked = true;
            }
            if (!this.activeRole && data.primaryRole) {
                this.switchRole(data.primaryRole);
            }
        } catch (error) {
            this.errorMessage = error?.body?.message || 'The portal could not load.';
        }
    }

    // Browser tab title: "<page> | PlaceReady".
    updateTitle() {
        // Still loading: leave the tab alone, so it doesn't flash a half-built title before the real one.
        if (this.isLoading || !this.activeRole) {
            return;
        }
        let label = '';
        const menu = MENUS[this.menuKey] || [];
        if (this.needsSetup) {
            label = 'Set Up Your Profile';
        } else if (this.activePage === 'snapshot') {
            label = 'Student';
        } else if (menu.length && this.activePage === menu[0].page) {
            // Each role's landing page is its dashboard: "Student Dashboard", "Mentor Dashboard", "Coordinator Dashboard".
            label = `${DASHBOARD_NAMES[this.activeRole] || ''} Dashboard`.trim();
        } else {
            const item = menu.find((m) => m.page === this.activePage);
            label = item ? item.label : '';
        }
        // Title case for the tab, e.g. "Action Plan | PlaceReady".
        const title = label ? `${label.replace(/\b\w/g, (c) => c.toUpperCase())} | PlaceReady` : 'PlaceReady';
        if (title !== this.lastTitle) {
            this.lastTitle = title;
            keepTitle(title);
        }
    }

    // Phone menu: slides in from the left; closes on a choice, the backdrop, the X or Esc.
    get sideClass() { return this.menuOpen ? 'side open' : 'side'; }
    get menuExpanded() { return this.menuOpen ? 'true' : 'false'; }

    handleMenuToggle() {
        this.menuOpen = !this.menuOpen;
    }

    closeMenu() {
        this.menuOpen = false;
    }

    handleMenuKey(event) {
        if (event.key === 'Escape') {
            this.menuOpen = false;
        }
    }

    // Light / dark: one button; the choice is remembered in this browser and overrides the device.
    handleTheme() {
        this.isDark = !this.isDark;
        this.applyTheme();
        saveChoice(this.isDark ? 'dark' : 'light');
        this.hasThemeChoice = true;
    }

    applyTheme() {
        this.template.host.classList.toggle('pr-dark', this.isDark);
    }

    get themeLabel() { return this.isDark ? 'Light mode' : 'Dark mode'; }
    get themeAria() { return this.isDark ? 'Switch to light mode' : 'Switch to dark mode'; }

    // Sign Out asks first, in the portal's own pop-up.
    handleSignOut() {
        this.menuOpen = false;
        this.confirmingSignOut = true;
        // Focus "Cancel" once the pop-up is drawn, so Enter never signs out by accident.
        Promise.resolve().then(() => {
            const cancel = this.template.querySelector('.confirm .cancel');
            if (cancel) {
                cancel.focus();
            }
        });
    }

    handleCancelSignOut() {
        this.confirmingSignOut = false;
    }

    handleConfirmKey(event) {
        if (event.key === 'Escape') {
            this.confirmingSignOut = false;
        }
    }

    handleConfirmSignOut() {
        this.signingOut = true;
        forgetAll();
        const siteRoot = (basePath || '').replace(/\/s$/, '');
        window.location.assign(`${siteRoot}/secur/logout.jsp`);
    }

    get signOutLabel() { return this.signingOut ? 'Signing out…' : 'Sign Out'; }

    // Fresh on every load: a coordinator may have reset this student's setup.
    async loadSetup() {
        try {
            this.setup = await getSetup();
        } catch (error) {
            // Without the setup state the portal still opens; setup is asked for again next time.
            this.setup = undefined;
        }
        this.setupChecked = true;
    }

    get needsSetup() {
        return this.activeRole === 'student' && this.setup?.required === true;
    }

    get isFoundation() {
        return this.setup?.track === 'Foundation';
    }

    get menuKey() {
        return this.activeRole === 'student' && this.isFoundation ? 'foundation' : this.activeRole;
    }

    get canResetSetup() {
        return this.activeRole === 'coordinator';
    }

    // The wizard's last screen: open the page the student chose.
    handleSetupFinished(event) {
        this.setup = { ...this.setup, required: false, track: event.detail.track };
        this.goTo(event.detail.page || 'home');
    }

    // A Foundation student switching to the Placement track goes back into setup.
    async handleReopenSetup() {
        await this.loadSetup();
        this.scrollToTop();
    }

    get sideStyle() {
        return !this.inSite && this.stickyTop
            ? `top:${this.stickyTop}px;max-height:calc(100vh - ${this.stickyTop + 20}px)`
            : '';
    }

    get isLoading() { return (!this.context || !this.setupChecked) && !this.errorMessage; }
    get showMenuSkeleton() { return this.isLoading && !this.hasRole; }
    get hasNoRole() { return this.context && !this.context.primaryRole; }
    get hasRole() { return Boolean(this.activeRole) && this.setupChecked; }
    get roleLabel() { return ROLE_LABELS[this.activeRole] || ''; }
    get showRoleSwitch() { return (this.context?.roles || []).length > 1; }

    get greeting() {
        const hour = new Date().getHours();
        const part = hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening';
        return `${part}, ${this.context?.firstName || ''}`;
    }

    get greetingNote() {
        const c = this.context || {};
        if (this.activeRole === 'mentor') {
            return `${c.menteeCount} students · ${c.queueCount} to verify · ${c.planCount} plans to review`;
        }
        if (this.activeRole === 'coordinator') {
            return 'Readiness across every student, and where the cohort needs help.';
        }
        return 'Here is where you stand, and what to do next.';
    }

    get roleOptions() {
        return (this.context?.roles || []).map((r) => ({
            value: r,
            label: ROLE_LABELS[r],
            className: 'pr-chip' + (r === this.activeRole ? ' on' : '')
        }));
    }

    get menuItems() {
        return (MENUS[this.menuKey] || []).map((m) => {
            const count = m.badge ? this.context?.[m.badge] || 0 : 0;
            const active = m.page === this.activePage || (m.page === 'students' && this.activePage === 'snapshot');
            return { ...m, count, hasBadge: count > 0, className: 'nav' + (active ? ' active' : '') };
        });
    }

    get isHome() { return this.activePage === 'home' && !this.isFoundation; }
    get isFoundationHome() { return this.activePage === 'home' && this.isFoundation; }
    get isTests() { return this.activePage === 'tests'; }
    get isActions() { return this.activePage === 'actions'; }
    get isPlan() { return this.activePage === 'plan'; }
    get isResume() { return this.activePage === 'resume'; }
    get isProfile() { return this.activePage === 'profile'; }
    get isMentorOverview() { return this.activePage === 'm-overview'; }
    get isMentorVerify() { return this.activePage === 'm-verify'; }
    get isMentorPlans() { return this.activePage === 'm-plans'; }
    get isCohort() { return this.activePage === 'cohort'; }
    get isStudents() { return this.activePage === 'students'; }
    get isSnapshot() { return this.activePage === 'snapshot'; }

    get studentListScope() {
        return this.activeRole === 'coordinator' ? 'all' : 'mentees';
    }

    switchRole(role) {
        this.activeRole = role;
        this.activePage = MENUS[role][0].page;
        this.snapshotId = undefined;
    }

    handleRole(event) {
        this.switchRole(event.currentTarget.dataset.role);
    }

    handleNav(event) {
        this.menuOpen = false;
        this.goTo(event.currentTarget.dataset.page);
    }

    // Child screens ask to move to another page (for example the arrow buttons on cards).
    handleNavigate(event) {
        this.goTo(event.detail.page, event.detail.assessmentId);
    }

    goTo(page, assessmentId) {
        this.testToOpen = assessmentId;
        this.activePage = page;
        this.snapshotId = undefined;
        this.scrollToTop();
    }

    scrollToTop() {
        if (this.inSite) {
            const scroller = this.template.querySelector(this.needsSetup ? '.app' : '.main');
            if (scroller) {
                scroller.scrollTo({ top: 0, behavior: 'smooth' });
            }
            return;
        }
        const app = this.template.querySelector('.app');
        if (app && app.getBoundingClientRect().top < 0) {
            window.scrollTo({ top: 0, behavior: 'smooth' });
        }
    }

    // Badge counts are fetched fresh (getContext is cached by the browser).
    async refreshCounts() {
        try {
            const counts = await getCounts();
            this.context = { ...this.context, menteeCount: counts.menteeCount, queueCount: counts.queueCount, planCount: counts.planCount };
        } catch (error) {
            // Badges are a convenience; the pages still work without them.
        }
    }

    // After a mentor verifies evidence or reviews a plan, refresh the menu badges.
    handleChanged() {
        this.refreshCounts();
    }

    handleOpenStudent(event) {
        this.returnPage = this.activePage;
        this.snapshotId = event.detail.studentId;
        this.activePage = 'snapshot';
        this.scrollToTop();
    }

    handleCloseSnapshot() {
        this.goTo(this.returnPage || 'students');
    }
}
