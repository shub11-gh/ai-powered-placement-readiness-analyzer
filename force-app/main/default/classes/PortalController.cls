/**
 * Backs the single Placement Portal page. Works out which roles the logged-in user has
 * (student, mentor, coordinator), lists the students they may look at, and returns a
 * short read-only "snapshot" of one student for mentors and coordinators.
 *
 * Runs without sharing because every method checks access explicitly:
 * a coordinator sees every student, a mentor only students whose Mentor__c is them,
 * a student only their own profile. The snapshot leaves out contact details, evidence
 * files and the AI text on purpose, so staff get the picture without the noise.
 */
public without sharing class PortalController {

    public static final String ROLE_STUDENT = 'student';
    public static final String ROLE_MENTOR = 'mentor';
    public static final String ROLE_COORDINATOR = 'coordinator';

    public class Context {
        @AuraEnabled public String userName { get; set; }
        @AuraEnabled public String firstName { get; set; }
        @AuraEnabled public String initials { get; set; }
        @AuraEnabled public Integer menteeCount { get; set; }
        @AuraEnabled public Integer queueCount { get; set; }
        @AuraEnabled public Integer planCount { get; set; }
        @AuraEnabled public List<String> roles { get; set; }
        @AuraEnabled public String primaryRole { get; set; }
        @AuraEnabled public Id studentProfileId { get; set; }
    }

    public class StudentRow {
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String usn { get; set; }
        @AuraEnabled public String branch { get; set; }
        @AuraEnabled public String role { get; set; }
        @AuraEnabled public Decimal score { get; set; }
        @AuraEnabled public String band { get; set; }
        @AuraEnabled public String mentorName { get; set; }
        @AuraEnabled public Decimal backlogs { get; set; }
    }

    public class AreaRow {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public Decimal score { get; set; }
        @AuraEnabled public Decimal required { get; set; }
        @AuraEnabled public Boolean assessed { get; set; }
        @AuraEnabled public Boolean meetsTarget { get; set; }
    }

    public class Snapshot {
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String usn { get; set; }
        @AuraEnabled public String branch { get; set; }
        @AuraEnabled public String role { get; set; }
        @AuraEnabled public String mentorName { get; set; }
        @AuraEnabled public Decimal score { get; set; }
        @AuraEnabled public String band { get; set; }
        @AuraEnabled public Decimal coverage { get; set; }
        @AuraEnabled public Decimal previousScore { get; set; }
        @AuraEnabled public List<AreaRow> areas { get; set; }
        @AuraEnabled public List<String> topGaps { get; set; }
        @AuraEnabled public Integer actionsDone { get; set; }
        @AuraEnabled public Integer actionsTotal { get; set; }
        @AuraEnabled public Integer actionsOverdue { get; set; }
        @AuraEnabled public Integer itemsToVerify { get; set; }
        @AuraEnabled public Integer assessmentsTaken { get; set; }
        @AuraEnabled public String planStatus { get; set; }
        @AuraEnabled public Date planDate { get; set; }
        @AuraEnabled public String track { get; set; }
        @AuraEnabled public String setupStatus { get; set; }
        @AuraEnabled public Decimal cgpa { get; set; }
        @AuraEnabled public String cgpaStatus { get; set; }
        @AuraEnabled public Decimal backlogs { get; set; }
    }

    // ------------------------------------------------------------------ who is this?

    @AuraEnabled(cacheable=true)
    public static Context getContext() {
        Id uid = UserInfo.getUserId();
        Context c = new Context();
        c.userName = UserInfo.getName();
        c.firstName = String.isBlank(UserInfo.getFirstName()) ? UserInfo.getName() : UserInfo.getFirstName();
        c.menteeCount = 0;
        c.queueCount = 0;
        c.planCount = 0;
        c.initials = initialsOf(UserInfo.getFirstName(), UserInfo.getLastName());
        c.roles = new List<String>();

        if (isCoordinator(uid)) {
            c.roles.add(ROLE_COORDINATOR);
        }
        if (isMentor(uid)) {
            c.roles.add(ROLE_MENTOR);
            addMentorCounts(c, uid);
        }
        List<Student_Profile__c> own = [SELECT Id FROM Student_Profile__c WHERE Student_User__c = :uid LIMIT 1];
        if (!own.isEmpty()) {
            c.roles.add(ROLE_STUDENT);
            c.studentProfileId = own[0].Id;
        }
        // Students first: a student account should open on the student's own view.
        c.primaryRole = c.roles.contains(ROLE_STUDENT) ? ROLE_STUDENT
            : c.roles.isEmpty() ? null : c.roles[0];
        return c;
    }

    /** Fresh mentor numbers for the menu badges (not cached, so they update after each action). */
    @AuraEnabled
    public static Context getCounts() {
        Context c = new Context();
        c.menteeCount = 0;
        c.queueCount = 0;
        c.planCount = 0;
        addMentorCounts(c, UserInfo.getUserId());
        return c;
    }

    /** Numbers for the mentor's menu badges and greeting. */
    private static void addMentorCounts(Context c, Id uid) {
        c.menteeCount = [SELECT COUNT() FROM Student_Profile__c WHERE Mentor__c = :uid];
        c.queueCount =
            [SELECT COUNT() FROM Skill__c WHERE Student_Profile__r.Mentor__c = :uid AND Evidence_Status__c = 'Pending Verification']
            + [SELECT COUNT() FROM Student_Achievement__c WHERE Student_Profile__r.Mentor__c = :uid AND Verification_Status__c = 'Pending Verification']
            + [SELECT COUNT() FROM Student_Profile__c WHERE Mentor__c = :uid AND CGPA__c != null AND CGPA_Status__c = null];
        c.planCount = latestPlansToReview(uid).size();
    }

    // ------------------------------------------------------------------ shared access rule

    /** The current user's own student profile, or null for staff without one. */
    public static Id ownProfileId() {
        List<Student_Profile__c> own = [SELECT Id FROM Student_Profile__c WHERE Student_User__c = :UserInfo.getUserId() LIMIT 1];
        return own.isEmpty() ? null : own[0].Id;
    }

    /**
     * One rule for every module: a student works only on their own profile; staff without a
     * profile may open a mentee (mentor) or anyone (coordinator or admin). Returns the profile
     * to use: the user's own, or for staff the requested one.
     */
    public static Id resolveStudent(Id requestedId) {
        Id own = ownProfileId();
        // Student pages always work on the signed-in student's own profile.
        if (own != null) {
            if (requestedId != null && requestedId != own) {
                throw new AuraHandledException('You can only open your own profile.');
            }
            return own;
        }
        if (requestedId == null) {
            throw new AuraHandledException('No student profile is linked to your Salesforce user.');
        }
        Id uid = UserInfo.getUserId();
        if (isCoordinator(uid)
            || [SELECT COUNT() FROM Student_Profile__c WHERE Id = :requestedId AND Mentor__c = :uid] > 0) {
            return requestedId;
        }
        throw new AuraHandledException('You can only open students assigned to you.');
    }

    @TestVisible
    public static Boolean isCoordinator(Id uid) {
        User u = [SELECT Profile.PermissionsModifyAllData FROM User WHERE Id = :uid];
        if (u.Profile.PermissionsModifyAllData) {
            return true;
        }
        return hasPermissionSet(uid, 'Placement_Coordinator');
    }

    @TestVisible
    private static Boolean isMentor(Id uid) {
        return hasPermissionSet(uid, 'Placement_Mentor')
            || [SELECT COUNT() FROM Student_Profile__c WHERE Mentor__c = :uid LIMIT 1] > 0;
    }

    private static Boolean hasPermissionSet(Id uid, String name) {
        return [SELECT COUNT() FROM PermissionSetAssignment
                WHERE AssigneeId = :uid AND PermissionSet.Name = :name LIMIT 1] > 0;
    }

    @TestVisible
    private static String initialsOf(String first, String last) {
        String s = (String.isBlank(first) ? '' : first.left(1)) + (String.isBlank(last) ? '' : last.left(1));
        return String.isBlank(s) ? '?' : s.toUpperCase();
    }

    /**
     * Plans waiting for this mentor: only each mentee's latest finished plan. An older plan
     * the student has already replaced is not worth reviewing.
     */
    public static List<AI_Analysis__c> latestPlansToReview(Id mentorId) {
        List<AI_Analysis__c> out = new List<AI_Analysis__c>();
        Set<Id> seen = new Set<Id>();
        for (AI_Analysis__c ai : [
            SELECT Id, Student_Profile__c, Student_Profile__r.Name, Job_Role__r.Name, Analysis_Date__c,
                   Personalised_Recommendations__c, Learning_Roadmap__c, Mentor_Review_Status__c
            FROM AI_Analysis__c
            WHERE Student_Profile__r.Mentor__c = :mentorId AND Analysis_Status__c = 'Completed'
            ORDER BY CreatedDate DESC
            LIMIT 2000
        ]) {
            if (seen.contains(ai.Student_Profile__c)) {
                continue;
            }
            seen.add(ai.Student_Profile__c);
            if (ai.Mentor_Review_Status__c == 'Pending Review') {
                out.add(ai);
            }
        }
        return out;
    }

    // ------------------------------------------------------------------ student list

    /** Coordinators get every student, mentors their mentees, others nobody. */
    @AuraEnabled
    public static List<StudentRow> listStudents() {
        Id uid = UserInfo.getUserId();
        Boolean coordinator = isCoordinator(uid);
        List<StudentRow> rows = new List<StudentRow>();
        List<Student_Profile__c> profiles;
        if (coordinator) {
            profiles = [SELECT Id, Name, USN__c, Branch__c, Target_Job_Role__c, Readiness_Role__c,
                               Readiness_Score__c, Readiness_Band__c, Mentor__c, Active_Backlogs__c
                        FROM Student_Profile__c ORDER BY Readiness_Score__c ASC NULLS FIRST, Name LIMIT 500];
        } else {
            profiles = [SELECT Id, Name, USN__c, Branch__c, Target_Job_Role__c, Readiness_Role__c,
                               Readiness_Score__c, Readiness_Band__c, Mentor__c, Active_Backlogs__c
                        FROM Student_Profile__c WHERE Mentor__c = :uid
                        ORDER BY Readiness_Score__c ASC NULLS FIRST, Name LIMIT 500];
        }
        Set<Id> mentorIds = new Set<Id>();
        for (Student_Profile__c s : profiles) {
            mentorIds.add(s.Mentor__c);
        }
        Map<Id, String> mentorNames = PersonNames.of(mentorIds);
        for (Student_Profile__c s : profiles) {
            StudentRow r = new StudentRow();
            r.studentId = s.Id;
            r.name = s.Name;
            r.usn = s.USN__c;
            r.branch = s.Branch__c;
            r.role = s.Readiness_Role__c != null ? s.Readiness_Role__c : s.Target_Job_Role__c;
            r.score = s.Readiness_Score__c;
            r.band = bandOf(s.Readiness_Band__c);
            r.backlogs = s.Active_Backlogs__c;
            r.mentorName = s.Mentor__c == null ? null : mentorNames.get(s.Mentor__c);
            rows.add(r);
        }
        return rows;
    }

    // ------------------------------------------------------------------ snapshot

    @AuraEnabled
    public static Snapshot getStudentSnapshot(Id studentId) {
        if (studentId == null) {
            throw new AuraHandledException('Choose a student first.');
        }
        List<Student_Profile__c> found = [
            SELECT Id, Name, USN__c, Branch__c, Target_Job_Role__c, Readiness_Role__c,
                   Readiness_Score__c, Readiness_Band__c, Readiness_Coverage__c,
                   Mentor__c, Student_User__c, Track__c, Setup_Status__c, Setup_Step__c,
                   CGPA__c, CGPA_Status__c, Active_Backlogs__c
            FROM Student_Profile__c WHERE Id = :studentId
        ];
        if (found.isEmpty()) {
            throw new AuraHandledException('That student could not be found.');
        }
        Student_Profile__c s = found[0];
        Id uid = UserInfo.getUserId();
        if (s.Mentor__c != uid && s.Student_User__c != uid && !isCoordinator(uid)) {
            throw new AuraHandledException('You can only view students assigned to you.');
        }

        Snapshot snap = new Snapshot();
        snap.studentId = s.Id;
        snap.name = s.Name;
        snap.usn = s.USN__c;
        snap.branch = s.Branch__c;
        snap.role = s.Readiness_Role__c != null ? s.Readiness_Role__c : s.Target_Job_Role__c;
        snap.mentorName = PersonNames.of(s.Mentor__c);
        snap.score = s.Readiness_Score__c;
        snap.band = bandOf(s.Readiness_Band__c);
        snap.coverage = s.Readiness_Coverage__c;
        snap.cgpa = s.CGPA__c;
        snap.cgpaStatus = cgpaStatusOf(s);
        snap.backlogs = s.Active_Backlogs__c;
        snap.track = String.isBlank(s.Track__c) ? SetupWizardController.TRACK_PLACEMENT : s.Track__c;
        snap.setupStatus = s.Setup_Status__c == SetupWizardController.STATUS_COMPLETED ? 'Completed'
            : s.Setup_Status__c == SetupWizardController.STATUS_IN_PROGRESS
                ? 'In progress (step ' + (s.Setup_Step__c == null ? 1 : s.Setup_Step__c.intValue()) + ')'
                : 'Not started';

        addAreas(snap, s.Id);

        List<Readiness_Assessment__c> history = [
            SELECT Readiness_Score__c FROM Readiness_Assessment__c
            WHERE Student_Profile__c = :s.Id ORDER BY Assessed_On__c DESC, Name DESC LIMIT 2
        ];
        snap.previousScore = history.size() == 2 ? history[1].Readiness_Score__c : null;

        snap.actionsDone = 0;
        snap.actionsTotal = 0;
        snap.actionsOverdue = 0;
        for (Action_Item__c a : [SELECT Status__c, Due_Date__c FROM Action_Item__c WHERE Student_Profile__c = :s.Id]) {
            snap.actionsTotal++;
            if (a.Status__c == 'Completed') {
                snap.actionsDone++;
            } else if (a.Due_Date__c != null && a.Due_Date__c < Date.today()) {
                snap.actionsOverdue++;
            }
        }

        snap.itemsToVerify =
            [SELECT COUNT() FROM Skill__c WHERE Student_Profile__c = :s.Id AND Evidence_Status__c = 'Pending Verification']
            + [SELECT COUNT() FROM Student_Achievement__c WHERE Student_Profile__c = :s.Id AND Verification_Status__c = 'Pending Verification']
            + (snap.cgpaStatus == CGPA_PENDING ? 1 : 0);
        snap.assessmentsTaken = [SELECT COUNT() FROM Assessment_Result__c WHERE Student_Profile__c = :s.Id];

        List<AI_Analysis__c> plans = [
            SELECT Analysis_Status__c, Mentor_Review_Status__c, Analysis_Date__c FROM AI_Analysis__c
            WHERE Student_Profile__c = :s.Id ORDER BY CreatedDate DESC LIMIT 1
        ];
        if (plans.isEmpty()) {
            snap.planStatus = 'No AI plan yet';
        } else if (plans[0].Analysis_Status__c != 'Completed') {
            snap.planStatus = 'AI plan ' + String.valueOf(plans[0].Analysis_Status__c).toLowerCase();
            snap.planDate = plans[0].Analysis_Date__c;
        } else {
            if (s.Mentor__c == null) {
                snap.planStatus = 'Ready, no mentor to review it';
            } else {
                snap.planStatus = String.isBlank(plans[0].Mentor_Review_Status__c) || plans[0].Mentor_Review_Status__c == 'Pending Review'
                    ? 'Waiting for mentor review' : plans[0].Mentor_Review_Status__c;
            }
            snap.planDate = plans[0].Analysis_Date__c;
        }
        return snap;
    }

    private static void addAreas(Snapshot snap, Id studentId) {
        snap.areas = new List<AreaRow>();
        snap.topGaps = new List<String>();
        ReadinessScoringService.Result r =
            ReadinessScoringService.calculate(new Set<Id>{ studentId }).get(studentId);
        if (r == null) {
            return;
        }
        ReadinessScoringService.RoleProfile role =
            r.role == null ? null : ReadinessScoringService.getRoles().get(r.role);
        for (String dim : ReadinessScoringService.DIMENSIONS) {
            AreaRow a = new AreaRow();
            a.label = ReadinessScoringService.DIMENSION_LABELS.get(dim);
            a.score = r.dimensions.get(dim);
            a.required = role == null ? null : role.required.get(dim);
            a.assessed = a.score != null;
            a.meetsTarget = a.assessed && a.required != null && a.score >= a.required;
            snap.areas.add(a);
        }
        for (ReadinessScoringService.Gap g : r.gaps) {
            if (snap.topGaps.size() == 3) {
                break;
            }
            snap.topGaps.add(g.label);
        }
    }

    public static final String CGPA_PENDING = 'Pending Verification';

    /** Verified, Rejected or Pending Verification; null when there is no CGPA. */
    public static String cgpaStatusOf(Student_Profile__c p) {
        if (p.CGPA__c == null) {
            return null;
        }
        return String.isBlank(p.CGPA_Status__c) ? CGPA_PENDING : p.CGPA_Status__c;
    }

    private static String bandOf(String band) {
        return String.isBlank(band) ? ReadinessScoringService.BAND_NOT_ASSESSED : band;
    }
}
