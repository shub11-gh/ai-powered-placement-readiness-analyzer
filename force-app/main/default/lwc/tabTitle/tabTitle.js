// Keeps our browser tab title. The site's router sets its own title (the page name in Builder, e.g. "Login")
// after our component has loaded, and again on navigation, so a one-off document.title is overwritten.

let wanted = '';
let observer;
let timer;

function apply() {
    try {
        if (wanted && document.title !== wanted) {
            document.title = wanted;
        }
    } catch (e) {
        // Not allowed here: the site's own title stays.
    }
}

// Sets the tab title and puts it back whenever the site changes it.
export function keepTitle(title) {
    wanted = title || '';
    apply();
    if (!observer) {
        try {
            observer = new MutationObserver(() => {
                // Wait for the router to finish before putting ours back; apply() does nothing when it is already ours.
                clearTimeout(timer);
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                timer = setTimeout(apply, 0);
            });
            const head = document.head || document.querySelector('head');
            observer.observe(head, { subtree: true, childList: true, characterData: true });
        } catch (e) {
            observer = null;
        }
    }
    // Safety net for routers that set the title late without our observer seeing it.
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    setTimeout(apply, 300);
}

// Stops guarding the title, e.g. when the component leaves the page.
export function releaseTitle() {
    wanted = '';
    clearTimeout(timer);
    if (observer) {
        observer.disconnect();
        observer = null;
    }
}
