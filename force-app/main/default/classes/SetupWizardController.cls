/**
 * First-login setup for students. The coordinator creates the account and the student
 * profile; the first time the student opens the portal, this wizard collects consent,
 * academic details and a track:
 *  - Foundation (placements two or more years away): interests and roles to explore.
 *    No readiness band and no alerts; the student can track an aptitude baseline.
 *  - Placement: resume and skills, GitHub, target role, then the readiness tests.
 *
 * Every method works only on the signed-in student's own profile (PortalController's rule),
 * except resetSetup, which is for coordinators. Progress is saved after each step, so a
 * student who closes the browser continues where they stopped.
 */
public without sharing class SetupWizardController {

    public static final String STATUS_NOT_STARTED = 'Not Started';
    public static final String STATUS_IN_PROGRESS = 'In Progress';
    public static final String STATUS_COMPLETED = 'Completed';
    public static final String TRACK_FOUNDATION = 'Foundation';
    public static final String TRACK_PLACEMENT = 'Placement';

    public static final List<String> INTERESTS = new List<String>{
        'AI and Machine Learning', 'Data and Analytics', 'Web Development', 'Mobile Apps',
        'Cloud and DevOps', 'Cybersecurity', 'Embedded and IoT', 'Testing and Quality',
        'CRM and Salesforce', 'Core Engineering'
    };
    public static final List<String> LEVELS = new List<String>{ 'Beginner', 'Intermediate', 'Advanced', 'Expert' };
    // Same categories the resume reader and the readiness score use.
    public static final List<String> SKILL_CATEGORIES = new List<String>{
        'Programming', 'Data Structures and Algorithms', 'Problem Solving', 'Database', 'Data Analytics',
        'Aptitude', 'Communication', 'Cloud Computing', 'Software Testing'
    };
    // A self-added skill starts at a proficiency that matches its level; the mentor adjusts it when verifying.
    private static final Map<String, Decimal> LEVEL_SCORE = new Map<String, Decimal>{
        'Beginner' => 40, 'Intermediate' => 60, 'Advanced' => 80, 'Expert' => 90
    };
    private static final Integer MAX_INTERESTS = 5;
    private static final Integer MAX_SKILLS_PER_ROLE = 5;
    public static final String SELF_REPORTED = 'Self Reported';

    public class Setup {
        @AuraEnabled public Boolean required { get; set; }
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public String resumeStatus { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Integer step { get; set; }
        @AuraEnabled public String track { get; set; }
        @AuraEnabled public String suggestedTrack { get; set; }
        @AuraEnabled public String firstName { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String usn { get; set; }
        @AuraEnabled public String branch { get; set; }
        @AuraEnabled public Decimal graduationYear { get; set; }
        @AuraEnabled public Decimal cgpa { get; set; }
        @AuraEnabled public Decimal backlogs { get; set; }
        @AuraEnabled public String personalEmail { get; set; }
        @AuraEnabled public String linkedin { get; set; }
        @AuraEnabled public String github { get; set; }
        @AuraEnabled public Boolean consentGiven { get; set; }
        @AuraEnabled public List<String> interests { get; set; }
        @AuraEnabled public List<String> exploreRoles { get; set; }
        @AuraEnabled public String targetRole { get; set; }
        @AuraEnabled public List<String> interestOptions { get; set; }
        @AuraEnabled public List<String> levelOptions { get; set; }
        @AuraEnabled public List<String> categoryOptions { get; set; }
    }

    public class RoleCard {
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public List<String> skills { get; set; }
        @AuraEnabled public Integer matches { get; set; }
    }

    public class SkillRow {
        @AuraEnabled public Id skillId { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String category { get; set; }
        @AuraEnabled public String level { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String notes { get; set; }
        @AuraEnabled public Boolean canRemove { get; set; }
    }

    public class TestRow {
        @AuraEnabled public Id assessmentId { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String category { get; set; }
        @AuraEnabled public Decimal minutes { get; set; }
        @AuraEnabled public Integer questions { get; set; }
    }

    // ------------------------------------------------------------------ state

    /** The wizard's state for the signed-in student. required = false for staff and finished students. */
    @AuraEnabled
    public static Setup getSetup() {
        Id sid = PortalController.ownProfileId();
        Setup s = new Setup();
        s.required = false;
        if (sid == null) {
            return s;
        }
        Student_Profile__c p = load(sid);
        s.studentId = p.Id;
        s.resumeStatus = p.Resume_Status__c;
        s.status = String.isBlank(p.Setup_Status__c) ? STATUS_NOT_STARTED : p.Setup_Status__c;
        s.required = s.status != STATUS_COMPLETED;
        s.step = p.Setup_Step__c == null ? 1 : p.Setup_Step__c.intValue();
        s.track = String.isBlank(p.Track__c) ? null : p.Track__c;
        s.suggestedTrack = suggestTrack(p.Graduation_Year__c, Date.today());
        s.firstName = String.isBlank(UserInfo.getFirstName()) ? p.Name : UserInfo.getFirstName();
        s.name = p.Name;
        s.usn = p.USN__c;
        s.branch = p.Branch__c;
        s.graduationYear = p.Graduation_Year__c;
        s.cgpa = p.CGPA__c;
        s.backlogs = p.Active_Backlogs__c;
        s.personalEmail = p.Personal_Email__c;
        s.linkedin = p.LinkedIn_URL__c;
        s.github = githubUser(p.GitHub_URL__c);
        s.consentGiven = p.Consent_Given_On__c != null;
        s.interests = splitList(p.Interests__c);
        s.exploreRoles = splitList(p.Explore_Roles__c);
        s.targetRole = p.Target_Job_Role__c == 'Not Decided' ? null : p.Target_Job_Role__c;
        s.interestOptions = INTERESTS;
        s.levelOptions = LEVELS;
        s.categoryOptions = SKILL_CATEGORIES;
        return s;
    }

    // ------------------------------------------------------------------ shared steps

    @AuraEnabled
    public static Setup saveConsent(Boolean agreed) {
        if (agreed != true) {
            throw new AuraHandledException('Please agree to the use of your data to continue.');
        }
        Student_Profile__c p = load(ownId());
        Student_Profile__c u = progress(p, 2);
        if (p.Consent_Given_On__c == null) {
            u.Consent_Given_On__c = Datetime.now();
        }
        update as system u;
        return getSetup();
    }

    @AuraEnabled
    public static Setup saveAcademic(Decimal graduationYear, Decimal cgpa, Decimal backlogs,
                                     String personalEmail, String linkedin) {
        Student_Profile__c p = load(ownId());
        Student_Profile__c u = progress(p, 3);
        applyAcademic(p, u, graduationYear, cgpa, backlogs, personalEmail, linkedin);
        update as system u;
        return getSetup();
    }

    /**
     * Checks the academic details and copies them to the update. Shared with the profile page.
     * A changed CGPA goes back to the mentor to be checked again.
     */
    public static void applyAcademic(Student_Profile__c p, Student_Profile__c u, Decimal graduationYear, Decimal cgpa,
                                     Decimal backlogs, String personalEmail, String linkedin) {
        List<String> problems = new List<String>();
        Integer thisYear = Date.today().year();
        if (graduationYear == null || graduationYear.scale() > 0
            || graduationYear < thisYear - 1 || graduationYear > thisYear + 6) {
            problems.add('Enter your graduation year (between ' + (thisYear - 1) + ' and ' + (thisYear + 6) + ').');
        }
        if (cgpa != null && (cgpa < 0 || cgpa > 10)) {
            problems.add('CGPA must be between 0 and 10. Leave it empty if you have no results yet.');
        }
        if (backlogs != null && (backlogs < 0 || backlogs > 60 || backlogs.scale() > 0)) {
            problems.add('Active backlogs must be a whole number, 0 or more.');
        }
        String email = String.isBlank(personalEmail) ? null : personalEmail.trim();
        if (email != null && !Pattern.matches('[^@\\s]+@[^@\\s]+\\.[^@\\s]+', email)) {
            problems.add('Enter a valid personal email, or leave it empty.');
        }
        String link = normaliseLinkedIn(linkedin);
        if (String.isNotBlank(linkedin) && link == null) {
            problems.add('Enter your LinkedIn profile link (linkedin.com/in/...), or leave it empty.');
        }
        if (!problems.isEmpty()) {
            throw new AuraHandledException(String.join(problems, ' '));
        }
        Decimal rounded = cgpa == null ? null : cgpa.setScale(2, RoundingMode.HALF_UP);
        if (p.CGPA__c != rounded) {
            u.CGPA_Status__c = null;
            u.CGPA_Notes__c = null;
        }
        u.Graduation_Year__c = graduationYear;
        u.CGPA__c = rounded;
        u.Active_Backlogs__c = backlogs == null ? 0 : backlogs;
        u.Personal_Email__c = email;
        u.LinkedIn_URL__c = link;
    }

    @AuraEnabled
    public static Setup saveTrack(String track) {
        if (track != TRACK_FOUNDATION && track != TRACK_PLACEMENT) {
            throw new AuraHandledException('Choose the Foundation track or the Placement track.');
        }
        Student_Profile__c p = load(ownId());
        Student_Profile__c u = progress(p, 4);
        // A different track has different later steps, so it starts again from step 4.
        if (p.Track__c != track) {
            u.Setup_Step__c = 4;
        }
        u.Track__c = track;
        update as system u;
        return getSetup();
    }

    // ------------------------------------------------------------------ Foundation track

    @AuraEnabled
    public static Setup saveInterests(List<String> interests) {
        List<String> picked = cleanList(interests);
        if (picked.isEmpty() || picked.size() > MAX_INTERESTS) {
            throw new AuraHandledException('Pick between 1 and ' + MAX_INTERESTS + ' interests.');
        }
        // Apex names ignore case, so a bare INTERESTS here would mean the "interests" parameter.
        for (String i : picked) {
            if (!SetupWizardController.INTERESTS.contains(i)) {
                throw new AuraHandledException('"' + i + '" is not one of the listed interests.');
            }
        }
        Student_Profile__c u = progress(load(ownId()), 5);
        u.Interests__c = String.join(picked, ';');
        update as system u;
        return getSetup();
    }

    /** Active roles with their key skills, the ones matching the student's interests first. */
    @AuraEnabled
    public static List<RoleCard> getRoles() {
        Student_Profile__c p = load(ownId());
        return roleCards(new Set<String>(splitList(p.Interests__c)));
    }

    @AuraEnabled
    public static Setup finishFoundation(List<String> roles) {
        List<String> picked = cleanList(roles);
        // Optional, and not limited: exploring roles never ties a student to one domain.
        Set<String> valid = activeRoleNames();
        for (String r : picked) {
            if (!valid.contains(r)) {
                throw new AuraHandledException('"' + r + '" is not an available role.');
            }
        }
        Student_Profile__c p = load(ownId());
        if (p.Track__c != TRACK_FOUNDATION) {
            throw new AuraHandledException('Choose the Foundation track first.');
        }
        Student_Profile__c u = progress(p, 6);
        u.Explore_Roles__c = picked.isEmpty() ? null : String.join(picked, ';').left(255);
        u.Setup_Status__c = STATUS_COMPLETED;
        update as system u;
        return getSetup();
    }

    // ------------------------------------------------------------------ Placement track

    @AuraEnabled
    public static List<SkillRow> getSkills() {
        return skillRows(ownId());
    }

    @AuraEnabled
    public static List<SkillRow> addSkill(String name, String category, String level) {
        Id sid = ownId();
        String n = name == null ? '' : name.normalizeSpace();
        if (String.isBlank(n) || n.length() > 80) {
            throw new AuraHandledException('Enter the skill name (up to 80 characters).');
        }
        if (!SKILL_CATEGORIES.contains(category)) {
            throw new AuraHandledException('Choose what kind of skill this is.');
        }
        if (!LEVELS.contains(level)) {
            throw new AuraHandledException('Choose your level for this skill.');
        }
        for (Skill__c sk : [SELECT Skill_Name__c FROM Skill__c WHERE Student_Profile__c = :sid]) {
            if (sk.Skill_Name__c != null && sk.Skill_Name__c.trim().equalsIgnoreCase(n)) {
                throw new AuraHandledException(n + ' is already in your list.');
            }
        }
        insert as system new Skill__c(
            Student_Profile__c = sid,
            Name = n,
            Skill_Name__c = n,
            Skill_Category__c = category,
            Skill_Level__c = level,
            Proficiency_Score__c = LEVEL_SCORE.get(level),
            Evidence_Source__c = SELF_REPORTED,
            Evidence_Status__c = 'Pending Verification'
        );
        return skillRows(sid);
    }

    /** Removes a skill the mentor has not verified yet. Verified skills stay. */
    @AuraEnabled
    public static List<SkillRow> removeSkill(Id skillId) {
        Id sid = ownId();
        List<Skill__c> found = [SELECT Id, Evidence_Status__c FROM Skill__c
                                WHERE Id = :skillId AND Student_Profile__c = :sid];
        if (found.isEmpty()) {
            throw new AuraHandledException('That skill could not be found in your list.');
        }
        if (!canRemove(found[0].Evidence_Status__c)) {
            throw new AuraHandledException('Your mentor has verified this skill, so it stays. Ask your mentor to change it.');
        }
        delete as system found;
        return skillRows(sid);
    }

    /** The skills step has nothing of its own to save (each change is saved as it happens). */
    @AuraEnabled
    public static Setup saveSkillsStep() {
        Student_Profile__c p = load(ownId());
        if (p.Track__c != TRACK_PLACEMENT) {
            throw new AuraHandledException('Choose the Placement track first.');
        }
        update as system progress(p, 5);
        return getSetup();
    }

    @AuraEnabled
    public static Setup saveGithub(String username) {
        Student_Profile__c u = progress(load(ownId()), 6);
        u.GitHub_URL__c = githubUrl(username);
        update as system u;
        return getSetup();
    }

    /** The full GitHub address for a username or link; null when empty. Shared with the profile page. */
    public static String githubUrl(String username) {
        String user = githubUser(username);
        if (String.isNotBlank(username) && user == null) {
            throw new AuraHandledException('Enter your GitHub username (letters, numbers and hyphens), or leave it empty.');
        }
        return user == null ? null : 'https://github.com/' + user;
    }

    /** Roles a student can prepare for. */
    public static List<String> targetRoles() {
        List<String> roles = new List<String>();
        for (Schema.PicklistEntry e : Student_Profile__c.Target_Job_Role__c.getDescribe().getPicklistValues()) {
            if (e.isActive() && e.getValue() != 'Not Decided') {
                roles.add(e.getValue());
            }
        }
        return roles;
    }

    /** The active tests, so the last step can show what the readiness tests are. */
    @AuraEnabled
    public static List<TestRow> getTests() {
        ownId();
        Map<Id, Integer> questionCount = new Map<Id, Integer>();
        for (AggregateResult ar : [
            SELECT Assessment__c a, COUNT(Id) n FROM Assessment_Question__c
            WHERE Is_Active__c = true AND Assessment__r.Is_Active__c = true GROUP BY Assessment__c
        ]) {
            questionCount.put((Id) ar.get('a'), (Integer) ar.get('n'));
        }
        // Basics first, in the foundations order (programming, DSA, DBMS, core CS, aptitude, communication).
        List<List<TestRow>> buckets = new List<List<TestRow>>();
        for (Integer i = 0; i <= FoundationController.categoryRank(null); i++) {
            buckets.add(new List<TestRow>());
        }
        for (Assessment__c a : [
            SELECT Id, Name, Assessment_Category__c, Duration_Minutes__c FROM Assessment__c
            WHERE Is_Active__c = true ORDER BY Name
        ]) {
            if (!questionCount.containsKey(a.Id)) {
                continue;
            }
            TestRow t = new TestRow();
            t.assessmentId = a.Id;
            t.name = a.Name;
            t.category = a.Assessment_Category__c;
            t.minutes = a.Duration_Minutes__c;
            t.questions = questionCount.get(a.Id);
            buckets[FoundationController.categoryRank(a.Assessment_Category__c)].add(t);
        }
        List<TestRow> rows = new List<TestRow>();
        for (List<TestRow> b : buckets) {
            rows.addAll(b);
        }
        return rows;
    }

    @AuraEnabled
    public static Setup finishPlacement(String targetRole) {
        if (!targetRoles().contains(targetRole)) {
            throw new AuraHandledException('Choose your target role.');
        }
        Student_Profile__c p = load(ownId());
        if (p.Track__c != TRACK_PLACEMENT) {
            throw new AuraHandledException('Choose the Placement track first.');
        }
        Student_Profile__c u = progress(p, 7);
        u.Target_Job_Role__c = targetRole;
        u.Setup_Status__c = STATUS_COMPLETED;
        update as system u;
        return getSetup();
    }

    // ------------------------------------------------------------------ changing track later

    /** A Foundation student whose placements are now close reopens setup at the track step. */
    @AuraEnabled
    public static Setup reopenAtTrack() {
        Student_Profile__c p = load(ownId());
        update as system new Student_Profile__c(Id = p.Id, Setup_Status__c = STATUS_IN_PROGRESS, Setup_Step__c = 3);
        return getSetup();
    }

    /** Coordinator only: the student goes through setup again at their next login. Their data is kept. */
    @AuraEnabled
    public static void resetSetup(Id studentId) {
        if (!PortalController.isCoordinator(UserInfo.getUserId())) {
            throw new AuraHandledException('Only the placement coordinator can reset a student\'s setup.');
        }
        if ([SELECT COUNT() FROM Student_Profile__c WHERE Id = :studentId] == 0) {
            throw new AuraHandledException('That student could not be found.');
        }
        update as system new Student_Profile__c(Id = studentId, Setup_Status__c = STATUS_NOT_STARTED, Setup_Step__c = 1);
    }

    // ------------------------------------------------------------------ helpers

    /** Placements start in the final year, so a student with two or more years to go starts on Foundation. */
    public static String suggestTrack(Decimal graduationYear, Date today) {
        if (graduationYear == null) {
            return TRACK_PLACEMENT;
        }
        // The academic year runs July to June; it ends in June of academicEnd.
        Integer academicEnd = today.month() >= 7 ? today.year() + 1 : today.year();
        return graduationYear.intValue() - academicEnd >= 2 ? TRACK_FOUNDATION : TRACK_PLACEMENT;
    }

    public static List<RoleCard> roleCards(Set<String> interests) {
        Map<String, RoleCard> byName = new Map<String, RoleCard>();
        List<RoleCard> cards = new List<RoleCard>();
        for (Job_Role__c r : [SELECT Name, Role_Description__c, Interest_Tags__c FROM Job_Role__c
                              WHERE Is_Active__c = true ORDER BY Name]) {
            RoleCard c = new RoleCard();
            c.name = r.Name;
            c.description = r.Role_Description__c;
            c.skills = new List<String>();
            c.matches = 0;
            for (String tag : splitList(r.Interest_Tags__c)) {
                if (interests.contains(tag)) {
                    c.matches++;
                }
            }
            byName.put(r.Name, c);
            cards.add(c);
        }
        for (Role_Skill_Requirement__c req : [
            SELECT Job_Role__r.Name, Required_Skill_Name__c FROM Role_Skill_Requirement__c
            WHERE Job_Role__r.Name IN :byName.keySet()
            ORDER BY Is_Mandatory__c DESC, Minimum_Proficiency__c DESC NULLS LAST, Required_Skill_Name__c
        ]) {
            RoleCard c = byName.get(req.Job_Role__r.Name);
            if (c.skills.size() < MAX_SKILLS_PER_ROLE && !c.skills.contains(req.Required_Skill_Name__c)) {
                c.skills.add(req.Required_Skill_Name__c);
            }
        }
        // Best matches first; ties keep the alphabetical order.
        List<RoleCard> sorted = new List<RoleCard>();
        for (Integer m = interests.size(); m >= 0; m--) {
            for (RoleCard c : cards) {
                if (c.matches == m) {
                    sorted.add(c);
                }
            }
        }
        return sorted;
    }

    private static Set<String> activeRoleNames() {
        Set<String> names = new Set<String>();
        for (Job_Role__c r : [SELECT Name FROM Job_Role__c WHERE Is_Active__c = true]) {
            names.add(r.Name);
        }
        return names;
    }

    private static List<SkillRow> skillRows(Id sid) {
        List<SkillRow> rows = new List<SkillRow>();
        for (Skill__c sk : [SELECT Id, Skill_Name__c, Skill_Category__c, Skill_Level__c, Evidence_Status__c,
                                   Verification_Notes__c
                            FROM Skill__c WHERE Student_Profile__c = :sid ORDER BY Skill_Name__c]) {
            SkillRow r = new SkillRow();
            r.skillId = sk.Id;
            r.name = sk.Skill_Name__c;
            r.category = sk.Skill_Category__c;
            r.level = sk.Skill_Level__c;
            r.status = sk.Evidence_Status__c;
            // Only a refusal needs explaining to the student.
            r.notes = sk.Evidence_Status__c == 'Rejected' ? sk.Verification_Notes__c : null;
            r.canRemove = canRemove(sk.Evidence_Status__c);
            rows.add(r);
        }
        return rows;
    }

    private static Boolean canRemove(String evidenceStatus) {
        return evidenceStatus != 'Verified' && evidenceStatus != 'Partially Verified';
    }

    private static Id ownId() {
        Id sid = PortalController.ownProfileId();
        if (sid == null) {
            throw new AuraHandledException('Setup is only for student accounts.');
        }
        return sid;
    }

    private static Student_Profile__c load(Id sid) {
        return [
            SELECT Id, Name, USN__c, Branch__c, Graduation_Year__c, CGPA__c, Active_Backlogs__c,
                   Personal_Email__c, LinkedIn_URL__c, GitHub_URL__c, Consent_Given_On__c,
                   Interests__c, Explore_Roles__c, Target_Job_Role__c, Track__c,
                   Setup_Status__c, Setup_Step__c, Resume_Status__c
            FROM Student_Profile__c WHERE Id = :sid
        ];
    }

    /** The update that records progress: never moves a student backwards, never reopens a finished setup. */
    private static Student_Profile__c progress(Student_Profile__c p, Integer nextStep) {
        Student_Profile__c u = new Student_Profile__c(Id = p.Id);
        Integer current = p.Setup_Step__c == null ? 1 : p.Setup_Step__c.intValue();
        u.Setup_Step__c = Math.max(current, nextStep);
        if (p.Setup_Status__c != STATUS_COMPLETED) {
            u.Setup_Status__c = STATUS_IN_PROGRESS;
        }
        return u;
    }

    private static List<String> cleanList(List<String> values) {
        List<String> out = new List<String>();
        for (String v : values == null ? new List<String>() : values) {
            if (String.isNotBlank(v) && !out.contains(v.trim())) {
                out.add(v.trim());
            }
        }
        return out;
    }

    public static List<String> splitList(String value) {
        List<String> out = new List<String>();
        if (String.isBlank(value)) {
            return out;
        }
        for (String v : value.split(';')) {
            if (String.isNotBlank(v)) {
                out.add(v.trim());
            }
        }
        return out;
    }

    /** "octocat", "@octocat" or "https://github.com/octocat" give "octocat"; anything else gives null. */
    @TestVisible
    private static String githubUser(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        String v = value.trim().removeEnd('/');
        Matcher m = Pattern.compile('(?i)^(?:https?://)?(?:www\\.)?github\\.com/([A-Za-z0-9-]{1,39})$').matcher(v);
        if (m.matches()) {
            return m.group(1);
        }
        v = v.removeStart('@');
        return Pattern.matches('[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})', v) ? v : null;
    }

    @TestVisible
    private static String normaliseLinkedIn(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        String v = value.trim();
        Matcher m = Pattern.compile('(?i)^(?:https?://)?(?:[a-z]{2,3}\\.)?linkedin\\.com/(in/[A-Za-z0-9_%-]{2,100})/?$').matcher(v);
        return m.matches() ? 'https://www.linkedin.com/' + m.group(1) : null;
    }
}
