/**
 * Re-scores students whenever their evidence changes: an assessment result,
 * a skill, an achievement, or the profile fields the score reads.
 * One handler for the four triggers; bulk-safe (one recalculation per transaction batch).
 */
public without sharing class ReadinessTriggerHandler {

    // Prevents re-entry when the scoring service updates Student_Profile__c.
    @TestVisible private static Boolean running = false;

    private static final List<Schema.SObjectField> PROFILE_INPUTS = new List<Schema.SObjectField>{
        Student_Profile__c.CGPA__c,
        Student_Profile__c.CGPA_Status__c,
        Student_Profile__c.Target_Job_Role__c,
        Student_Profile__c.GitHub_URL__c,
        Student_Profile__c.LinkedIn_URL__c,
        Student_Profile__c.Track__c
    };

    /** For Assessment_Result__c, Skill__c and Student_Achievement__c triggers. */
    public static void onEvidenceChange(List<SObject> newRows, List<SObject> oldRows) {
        Set<Id> studentIds = new Set<Id>();
        collect(newRows, studentIds);
        collect(oldRows, studentIds);
        rescore(studentIds);
    }

    // One person, one role. Off inside other tests, whose running user is an admin that
    // holds the coordinator permission set and doubles as student and mentor in test data.
    @TestVisible
    private static Boolean enforceRoles = !Test.isRunningTest();

    /**
     * Before insert / before update: a student profile may only be linked to a student
     * login, and its mentor must be a mentor login (never the student themself).
     */
    public static void enforceOneRolePerPerson(List<Student_Profile__c> newRows, Map<Id, Student_Profile__c> oldMap) {
        if (!enforceRoles) {
            return;
        }
        Set<Id> users = new Set<Id>();
        for (Student_Profile__c p : newRows) {
            users.add(p.Student_User__c);
            users.add(p.Mentor__c);
        }
        users.remove(null);
        if (users.isEmpty()) {
            return;
        }
        Map<Id, Set<String>> roles = new Map<Id, Set<String>>();
        for (PermissionSetAssignment a : [
            SELECT AssigneeId, PermissionSet.Name FROM PermissionSetAssignment
            WHERE AssigneeId IN :users
              AND PermissionSet.Name IN ('Placement_Student', 'Placement_Mentor', 'Placement_Coordinator')
        ]) {
            if (!roles.containsKey(a.AssigneeId)) {
                roles.put(a.AssigneeId, new Set<String>());
            }
            roles.get(a.AssigneeId).add(a.PermissionSet.Name);
        }
        for (Student_Profile__c p : newRows) {
            Student_Profile__c old = oldMap == null ? null : oldMap.get(p.Id);
            if (p.Student_User__c != null && (old == null || old.Student_User__c != p.Student_User__c)) {
                Set<String> r = roles.get(p.Student_User__c);
                if (r != null && (r.contains('Placement_Mentor') || r.contains('Placement_Coordinator'))) {
                    p.Student_User__c.addError('This login belongs to a mentor or coordinator. '
                        + 'One person has one role, so it cannot be linked to a student profile.');
                }
            }
            if (p.Mentor__c != null && (old == null || old.Mentor__c != p.Mentor__c)) {
                Set<String> r = roles.get(p.Mentor__c);
                if (p.Mentor__c == p.Student_User__c) {
                    p.Mentor__c.addError('A student cannot be their own mentor.');
                } else if (r == null || !r.contains('Placement_Mentor')) {
                    p.Mentor__c.addError('Choose a mentor login (one with the Placement Mentor permission set).');
                }
            }
        }
    }

    /**
     * Before insert / before update: the linked student user owns their profile, so with
     * Private sharing each student sees only their own record (and its child records).
     */
    public static void assignOwner(List<Student_Profile__c> newRows, Map<Id, Student_Profile__c> oldMap) {
        for (Student_Profile__c p : newRows) {
            Student_Profile__c old = oldMap == null ? null : oldMap.get(p.Id);
            Boolean linkChanged = old == null || old.Student_User__c != p.Student_User__c;
            if (p.Student_User__c != null && linkChanged) {
                p.OwnerId = p.Student_User__c;
            }
        }
    }

    /**
     * After insert / after update: the assigned mentor gets edit access to the mentee's
     * profile (and so to its skills, achievements, results and plans). The share is moved
     * when the mentor changes, and re-added when the owner changes (Salesforce removes
     * manual shares on an owner change).
     */
    public static void shareWithMentor(List<Student_Profile__c> newRows, Map<Id, Student_Profile__c> oldMap) {
        List<Student_Profile__Share> toAdd = new List<Student_Profile__Share>();
        Map<Id, Id> toRemove = new Map<Id, Id>(); // profile -> former mentor
        for (Student_Profile__c p : newRows) {
            Student_Profile__c old = oldMap == null ? null : oldMap.get(p.Id);
            Boolean mentorChanged = old == null || old.Mentor__c != p.Mentor__c;
            Boolean ownerChanged = old != null && old.OwnerId != p.OwnerId;
            if (old != null && old.Mentor__c != null && old.Mentor__c != p.Mentor__c) {
                toRemove.put(p.Id, old.Mentor__c);
            }
            if (p.Mentor__c != null && p.Mentor__c != p.OwnerId && (mentorChanged || ownerChanged)) {
                toAdd.add(new Student_Profile__Share(
                    ParentId = p.Id,
                    UserOrGroupId = p.Mentor__c,
                    AccessLevel = 'Edit',
                    RowCause = Schema.Student_Profile__Share.RowCause.Manual
                ));
            }
        }
        if (!toRemove.isEmpty()) {
            List<Student_Profile__Share> stale = new List<Student_Profile__Share>();
            for (Student_Profile__Share sh : [
                SELECT Id, ParentId, UserOrGroupId FROM Student_Profile__Share
                WHERE ParentId IN :toRemove.keySet() AND RowCause = :Schema.Student_Profile__Share.RowCause.Manual
            ]) {
                if (toRemove.get(sh.ParentId) == sh.UserOrGroupId) {
                    stale.add(sh);
                }
            }
            delete as system stale;
        }
        if (!toAdd.isEmpty()) {
            // allOrNone false: a mentor who already has access (e.g. an admin) is simply skipped.
            Database.insert(toAdd, false, AccessLevel.SYSTEM_MODE);
        }
    }

    /** For the Student_Profile__c trigger (after insert / after update). */
    public static void onProfileChange(List<Student_Profile__c> newRows, Map<Id, Student_Profile__c> oldMap) {
        Set<Id> studentIds = new Set<Id>();
        for (Student_Profile__c p : newRows) {
            Student_Profile__c old = oldMap == null ? null : oldMap.get(p.Id);
            if (old == null) {
                studentIds.add(p.Id);
                continue;
            }
            for (Schema.SObjectField f : PROFILE_INPUTS) {
                if (p.get(f) != old.get(f)) {
                    studentIds.add(p.Id);
                    break;
                }
            }
        }
        rescore(studentIds);
    }

    private static void collect(List<SObject> rows, Set<Id> sink) {
        if (rows == null) {
            return;
        }
        for (SObject row : rows) {
            Id studentId = (Id) row.get('Student_Profile__c');
            if (studentId != null) {
                sink.add(studentId);
            }
        }
    }

    private static void rescore(Set<Id> studentIds) {
        if (running || studentIds.isEmpty()) {
            return;
        }
        running = true;
        try {
            ReadinessScoringService.recalculate(studentIds);
        } finally {
            running = false;
        }
    }
}
