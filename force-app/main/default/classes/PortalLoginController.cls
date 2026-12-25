/**
 * Sign-in and password reset for the PlaceReady site (Experience Cloud). Runs as the site's guest user.
 * Students, mentors and the coordinator are internal users; the site allows employees to
 * log in directly, so Site.login works for them.
 *
 * People may type their username or their email. An email is turned into the username only
 * when exactly one active user has it. A wrong username and a wrong password get the same
 * message, so the page never reveals whether an account exists; only an account that is locked
 * after too many attempts, or switched off, gets its own message, so the person knows what to do.
 */
public without sharing class PortalLoginController {

    @TestVisible
    private static final String FAILED = 'Incorrect username or password. Check both and try again; passwords are case-sensitive.';
    @TestVisible
    private static final String LOCKED = 'Too many wrong attempts, so this account is locked for a short while. Try again later, or ask your placement coordinator to unlock it.';
    @TestVisible
    private static final String INACTIVE = 'This account is not active. Contact your placement coordinator.';

    /** Returns the address to open after a successful sign-in. */
    @AuraEnabled
    public static String login(String username, String password, String startUrl) {
        if (String.isBlank(username) || String.isBlank(password)) {
            throw new AuraHandledException('Enter your username or email, and your password.');
        }
        String user = resolveUsername(username.trim());
        String target = safeStartUrl(startUrl);
        PageReference next;
        try {
            next = Site.login(user, password, target);
        } catch (Exception e) {
            next = null;
        }
        if (next == null) {
            throw new AuraHandledException(failureMessage(user));
        }
        return next.getUrl();
    }

    /** Why a sign-in failed, in words the person can act on. */
    @TestVisible
    private static String failureMessage(String username) {
        List<User> found = [SELECT Id, IsActive FROM User WHERE Username = :username WITH SYSTEM_MODE LIMIT 1];
        if (found.isEmpty()) {
            return FAILED;
        }
        if (!found[0].IsActive) {
            return INACTIVE;
        }
        List<UserLogin> state = [
            SELECT IsFrozen, IsPasswordLocked FROM UserLogin WHERE UserId = :found[0].Id WITH SYSTEM_MODE LIMIT 1
        ];
        if (!state.isEmpty() && state[0].IsFrozen) {
            return INACTIVE;
        }
        if (!state.isEmpty() && state[0].IsPasswordLocked) {
            return LOCKED;
        }
        return FAILED;
    }

    /**
     * Sends Salesforce's password-reset email. Always ends the same way, whether or not the
     * account exists, so the page never reveals who has an account.
     */
    @AuraEnabled
    public static void forgotPassword(String username) {
        if (String.isBlank(username)) {
            throw new AuraHandledException('Enter your username or email.');
        }
        try {
            Site.forgotPassword(resolveUsername(username.trim()));
        } catch (Exception e) {
            // Deliberately silent: see above.
        }
    }

    /** Username as typed, or the username of the one active user with that email. */
    @TestVisible
    private static String resolveUsername(String input) {
        if (!input.contains('@')) {
            return input;
        }
        List<User> exact = [
            SELECT Username FROM User WHERE Username = :input AND IsActive = true WITH SYSTEM_MODE LIMIT 1
        ];
        if (!exact.isEmpty()) {
            return exact[0].Username;
        }
        List<User> byEmail = [
            SELECT Username FROM User WHERE Email = :input AND IsActive = true WITH SYSTEM_MODE LIMIT 2
        ];
        return byEmail.size() == 1 ? byEmail[0].Username : input;
    }

    /** Only a path inside the site is allowed, so the page cannot be used to send people elsewhere. */
    @TestVisible
    private static String safeStartUrl(String startUrl) {
        if (String.isBlank(startUrl)) {
            return null;
        }
        String s = startUrl.trim();
        Boolean isLocalPath = s.startsWith('/') && !s.startsWith('//') && !s.contains('\\') && !s.containsIgnoreCase('://');
        return isLocalPath ? s : null;
    }
}
