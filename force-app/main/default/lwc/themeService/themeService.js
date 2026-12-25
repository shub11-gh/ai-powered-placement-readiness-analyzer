/**
 * Light / dark theme shared by the sign-in screen and the portal.
 *
 * By default PlaceReady follows the device's setting (and switches live when the device does).
 * Once someone presses the theme button, their choice is remembered in this browser and wins,
 * until they pick "Use device setting" again. Browser storage can be missing or blocked:
 * then the device setting is simply used.
 */
const THEME_KEY = 'placeready-theme';
const DARK_QUERY = '(prefers-color-scheme: dark)';

/** 'light', 'dark', or null when following the device. */
export function savedChoice() {
    try {
        const value = window.localStorage.getItem(THEME_KEY);
        return value === 'light' || value === 'dark' ? value : null;
    } catch (e) {
        return null;
    }
}

export function saveChoice(value) {
    try {
        window.localStorage.setItem(THEME_KEY, value);
    } catch (e) {
        // Not remembered; the change still applies for this visit.
    }
}

export function clearChoice() {
    try {
        window.localStorage.removeItem(THEME_KEY);
    } catch (e) {
        // Nothing stored.
    }
}

export function deviceIsDark() {
    try {
        return Boolean(window.matchMedia && window.matchMedia(DARK_QUERY).matches);
    } catch (e) {
        return false;
    }
}

/** True when the page should be dark right now. */
export function shouldBeDark() {
    const choice = savedChoice();
    return choice ? choice === 'dark' : deviceIsDark();
}

/**
 * Calls onChange(isDark) when the device switches between light and dark.
 * Returns a function that stops listening.
 */
export function watchDevice(onChange) {
    let query;
    try {
        query = window.matchMedia ? window.matchMedia(DARK_QUERY) : null;
    } catch (e) {
        query = null;
    }
    if (!query) {
        return () => {};
    }
    const listener = (event) => onChange(event.matches);
    if (query.addEventListener) {
        query.addEventListener('change', listener);
        return () => query.removeEventListener('change', listener);
    }
    query.addListener(listener);
    return () => query.removeListener(listener);
}
