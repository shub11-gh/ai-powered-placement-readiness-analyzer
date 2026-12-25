import { keepTitle, releaseTitle } from 'c/tabTitle';
import { LightningElement } from 'lwc';
import { loadStyle } from 'lightning/platformResourceLoader';
import { shouldBeDark, savedChoice, watchDevice } from 'c/themeService';
import PORTAL_FONT from '@salesforce/resourceUrl/PortalFont';
import login from '@salesforce/apex/PortalLoginController.login';
import forgotPassword from '@salesforce/apex/PortalLoginController.forgotPassword';

export default class PortalLogin extends LightningElement {
    username = '';
    password = '';
    showPassword = false;
    busy = false;
    errorMessage = '';
    // 'login' | 'forgot' | 'sent': the reset steps live on this same screen.
    view = 'login';
    capsOn = false;

    connectedCallback() {
        keepTitle('Sign In | PlaceReady');
        // Same theme as the portal: the device's setting, or the choice saved in this browser.
        this.applyTheme(shouldBeDark());
        this.stopWatching = watchDevice((dark) => {
            if (!savedChoice()) {
                this.applyTheme(dark);
            }
        });
        // The font is a nice-to-have: the page works with the fallback fonts if it cannot load.
        loadStyle(this, PORTAL_FONT + '/font.css').catch(() => {});
        // The sign-in screen covers the whole window, so the site page behind it must not scroll.
        try { document.documentElement.style.overflow = 'hidden'; } catch (e) { /* not allowed: harmless */ }
    }

    disconnectedCallback() {
        releaseTitle();
        if (this.stopWatching) {
            this.stopWatching();
        }
        try { document.documentElement.style.overflow = ''; } catch (e) { /* not allowed: harmless */ }
    }

    applyTheme(dark) {
        this.template.host.classList.toggle('pr-dark', dark);
    }

    get passwordType() { return this.showPassword ? 'text' : 'password'; }
    get toggleAria() { return this.showPassword ? 'Hide password' : 'Show password'; }
    get buttonLabel() { return this.busy ? 'Signing in…' : 'Sign in'; }
    get isLogin() { return this.view === 'login'; }
    get isForgot() { return this.view === 'forgot'; }
    get isSent() { return this.view === 'sent'; }
    get resetLabel() { return this.busy ? 'Sending…' : 'Send reset link'; }

    // Usernames and emails never contain spaces, so any typed or pasted space is dropped.
    handleUsername(event) {
        const clean = (event.target.value || '').replace(/\s+/g, '');
        if (clean !== event.target.value) {
            event.target.value = clean;
        }
        this.username = clean;
        this.errorMessage = '';
    }

    // Spaces before or after a pasted password are dropped.
    handlePassword(event) {
        const clean = (event.target.value || '').trim();
        if (clean !== event.target.value) {
            event.target.value = clean;
        }
        this.password = clean;
        this.errorMessage = '';
    }

    handleToggle() {
        this.showPassword = !this.showPassword;
    }

    // Warn while Caps Lock is on in the password box: a common reason for "incorrect password".
    handleCapsCheck(event) {
        this.capsOn = Boolean(event.getModifierState && event.getModifierState('CapsLock'));
    }

    handlePasswordBlur() {
        this.capsOn = false;
    }

    // Salesforce sends people back here with the page they wanted in ?startURL=.
    get startUrl() {
        try {
            return new URLSearchParams(window.location.search).get('startURL');
        } catch (e) {
            return null;
        }
    }

    async handleSubmit(event) {
        event.preventDefault();
        if (this.busy) {
            return;
        }
        if (!this.username || !this.password) {
            this.errorMessage = 'Enter your username or email, and your password.';
            return;
        }
        this.busy = true;
        this.errorMessage = '';
        try {
            const next = await login({ username: this.username, password: this.password, startUrl: this.startUrl });
            window.location.assign(next);
        } catch (error) {
            this.errorMessage = error?.body?.message
                || 'Could not reach PlaceReady. Check your internet connection and try again.';
            this.password = '';
            this.busy = false;
        }
    }

    handleShowForgot(event) {
        event.preventDefault();
        this.view = 'forgot';
        this.errorMessage = '';
        this.password = '';
    }

    handleBackToLogin(event) {
        if (event) {
            event.preventDefault();
        }
        this.view = 'login';
        this.errorMessage = '';
        this.busy = false;
    }

    async handleReset(event) {
        event.preventDefault();
        if (this.busy) {
            return;
        }
        if (!this.username) {
            this.errorMessage = 'Enter your username or email.';
            return;
        }
        this.busy = true;
        this.errorMessage = '';
        try {
            await forgotPassword({ username: this.username });
            this.view = 'sent';
        } catch (error) {
            this.errorMessage = error?.body?.message
                || 'Could not reach PlaceReady. Check your internet connection and try again.';
        } finally {
            this.busy = false;
        }
    }
}
