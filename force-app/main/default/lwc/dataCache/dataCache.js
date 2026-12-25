/**
 * Remembers the last answer each portal page got from Salesforce, for this browser tab only.
 *
 * Pages show the remembered answer at once when they open again, then always ask Salesforce
 * for fresh data and replace it a moment later ("show, then refresh"). So moving between pages
 * is instant, while scores, plans and badges are never more than a second or two behind.
 * Nothing is written to disk: a page reload or signing out starts empty.
 */
const store = new Map();

export function peek(key) {
    return store.has(key) ? store.get(key) : undefined;
}

export function remember(key, value) {
    if (value === undefined || value === null) {
        store.delete(key);
    } else {
        store.set(key, value);
    }
}

export function forgetAll() {
    store.clear();
}
