/**
 * People's display names, built from first and last name.
 *
 * On the Experience Cloud site Salesforce can show a nickname in place of a user's Name
 * (the demo accounts' nicknames look like usernames), so pages ask here for the real name.
 * Only names are read, so the query runs in system mode.
 */
public with sharing class PersonNames {

    /** Full names keyed by user Id. Missing or blank users are left out. */
    public static Map<Id, String> of(Set<Id> userIds) {
        Map<Id, String> names = new Map<Id, String>();
        if (userIds == null) {
            return names;
        }
        userIds.remove(null);
        if (userIds.isEmpty()) {
            return names;
        }
        for (User u : [SELECT Id, FirstName, LastName FROM User WHERE Id IN :userIds WITH SYSTEM_MODE]) {
            String full = ((u.FirstName == null ? '' : u.FirstName) + ' ' + (u.LastName == null ? '' : u.LastName)).trim();
            if (String.isNotBlank(full)) {
                names.put(u.Id, full);
            }
        }
        return names;
    }

    /** One person's full name, or null. */
    public static String of(Id userId) {
        return userId == null ? null : of(new Set<Id>{ userId }).get(userId);
    }
}
