/**
 * The student's own profile page, used after first-login setup: academic details, links,
 * target role, skills and achievements (projects, internships, certifications).
 *
 * Every method works only on the signed-in student's own profile. Anything that adds to the
 * readiness score starts as "Pending Verification", and verified items can no longer be
 * removed here, so a student can never approve their own evidence.
 */
public without sharing class StudentProfileController {

    public static final List<String> TYPES = new List<String>{ 'Project', 'Internship', 'Certification' };
    private static final Integer MAX_ACHIEVEMENTS = 40;

    public class AchievementRow {
        @AuraEnabled public Id achievementId { get; set; }
        @AuraEnabled public String type { get; set; }
        @AuraEnabled public String title { get; set; }
        @AuraEnabled public String organization { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public String url { get; set; }
        @AuraEnabled public Date startDate { get; set; }
        @AuraEnabled public Date endDate { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String notes { get; set; }
        @AuraEnabled public Boolean canRemove { get; set; }
    }

    public class ProfilePage {
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String usn { get; set; }
        @AuraEnabled public String branch { get; set; }
        @AuraEnabled public String mentorName { get; set; }
        @AuraEnabled public Decimal graduationYear { get; set; }
        @AuraEnabled public Decimal cgpa { get; set; }
        @AuraEnabled public String cgpaStatus { get; set; }
        @AuraEnabled public String cgpaNotes { get; set; }
        @AuraEnabled public Decimal backlogs { get; set; }
        @AuraEnabled public String personalEmail { get; set; }
        @AuraEnabled public String linkedin { get; set; }
        @AuraEnabled public String github { get; set; }
        @AuraEnabled public String targetRole { get; set; }
        @AuraEnabled public Boolean foundation { get; set; }
        @AuraEnabled public List<String> roleOptions { get; set; }
        @AuraEnabled public List<String> categoryOptions { get; set; }
        @AuraEnabled public List<String> levelOptions { get; set; }
        @AuraEnabled public List<String> typeOptions { get; set; }
        @AuraEnabled public List<SetupWizardController.SkillRow> skills { get; set; }
        @AuraEnabled public List<AchievementRow> achievements { get; set; }
    }

    @AuraEnabled
    public static ProfilePage getProfile() {
        Student_Profile__c p = load(ownId());
        ProfilePage result = new ProfilePage();
        result.name = p.Name;
        result.usn = p.USN__c;
        result.branch = p.Branch__c;
        result.mentorName = PersonNames.of(p.Mentor__c);
        result.graduationYear = p.Graduation_Year__c;
        result.cgpa = p.CGPA__c;
        result.cgpaStatus = PortalController.cgpaStatusOf(p);
        result.cgpaNotes = result.cgpaStatus == 'Rejected' ? p.CGPA_Notes__c : null;
        result.backlogs = p.Active_Backlogs__c;
        result.personalEmail = p.Personal_Email__c;
        result.linkedin = p.LinkedIn_URL__c;
        result.github = p.GitHub_URL__c;
        result.targetRole = p.Target_Job_Role__c == 'Not Decided' ? null : p.Target_Job_Role__c;
        result.foundation = p.Track__c == SetupWizardController.TRACK_FOUNDATION;
        result.roleOptions = SetupWizardController.targetRoles();
        result.categoryOptions = SetupWizardController.SKILL_CATEGORIES;
        result.levelOptions = SetupWizardController.LEVELS;
        result.typeOptions = TYPES;
        result.skills = SetupWizardController.getSkills();
        result.achievements = achievementRows(p.Id);
        return result;
    }

    /** Saves details, links and target role together. Re-scores via the profile trigger. */
    @AuraEnabled
    public static ProfilePage saveDetails(Decimal graduationYear, Decimal cgpa, Decimal backlogs, String personalEmail,
                                          String linkedin, String github, String targetRole) {
        Student_Profile__c p = load(ownId());
        Student_Profile__c u = new Student_Profile__c(Id = p.Id);
        SetupWizardController.applyAcademic(p, u, graduationYear, cgpa, backlogs, personalEmail, linkedin);
        u.GitHub_URL__c = SetupWizardController.githubUrl(github);
        // Foundation students have no target role yet; they choose one when they move to Placement.
        if (p.Track__c != SetupWizardController.TRACK_FOUNDATION) {
            if (!SetupWizardController.targetRoles().contains(targetRole)) {
                throw new AuraHandledException('Choose your target role.');
            }
            u.Target_Job_Role__c = targetRole;
        }
        update as system u;
        return getProfile();
    }

    @AuraEnabled
    public static ProfilePage addSkill(String name, String category, String level) {
        SetupWizardController.addSkill(name, category, level);
        return getProfile();
    }

    @AuraEnabled
    public static ProfilePage removeSkill(Id skillId) {
        SetupWizardController.removeSkill(skillId);
        return getProfile();
    }

    @AuraEnabled
    public static ProfilePage addAchievement(String type, String title, String organization, String url,
                                             String description, Date startDate, Date endDate) {
        Id sid = ownId();
        String t = title == null ? '' : title.normalizeSpace();
        String org = organization == null ? '' : organization.normalizeSpace();
        String text = description == null ? '' : description.trim();
        String link = cleanUrl(url);
        List<String> problems = new List<String>();
        if (!TYPES.contains(type)) {
            problems.add('Choose project, internship or certification.');
        }
        if (String.isBlank(t) || t.length() > 150) {
            problems.add('Enter a title (up to 150 characters).');
        }
        if (org.length() > 150) {
            problems.add('Keep the organization under 150 characters.');
        }
        if (type != 'Project' && String.isBlank(org)) {
            problems.add('Enter who gave you the internship or certificate.');
        }
        if (text.length() > 1000) {
            problems.add('Keep the description under 1,000 characters.');
        }
        if (String.isNotBlank(url) && link == null) {
            problems.add('Enter a full web link, for example https://github.com/you/project.');
        }
        if (startDate != null && startDate > Date.today()) {
            problems.add('The start date cannot be in the future.');
        }
        if (startDate != null && endDate != null && endDate < startDate) {
            problems.add('The end date cannot be before the start date.');
        }
        if (!problems.isEmpty()) {
            throw new AuraHandledException(String.join(problems, ' '));
        }
        List<Student_Achievement__c> existing = [
            SELECT Title__c, Achievement_Type__c FROM Student_Achievement__c WHERE Student_Profile__c = :sid
        ];
        if (existing.size() >= MAX_ACHIEVEMENTS) {
            throw new AuraHandledException('You have reached the limit of ' + MAX_ACHIEVEMENTS + ' items. Remove one first.');
        }
        for (Student_Achievement__c a : existing) {
            if (a.Achievement_Type__c == type && a.Title__c != null && a.Title__c.trim().equalsIgnoreCase(t)) {
                throw new AuraHandledException(t + ' is already in your list.');
            }
        }
        insert as system new Student_Achievement__c(
            Student_Profile__c = sid,
            Name = t.left(80),
            Title__c = t,
            Achievement_Type__c = type,
            Organization__c = String.isBlank(org) ? null : org,
            Achievement_URL__c = link,
            Description__c = String.isBlank(text) ? null : text,
            Start_Date__c = startDate,
            End_Date__c = endDate,
            Verification_Status__c = 'Pending Verification'
        );
        return getProfile();
    }

    /** Removes an item the mentor has not verified. Verified items stay. */
    @AuraEnabled
    public static ProfilePage removeAchievement(Id achievementId) {
        Id sid = ownId();
        List<Student_Achievement__c> found = [
            SELECT Id, Verification_Status__c FROM Student_Achievement__c
            WHERE Id = :achievementId AND Student_Profile__c = :sid
        ];
        if (found.isEmpty()) {
            throw new AuraHandledException('That item could not be found in your list.');
        }
        if (found[0].Verification_Status__c == 'Verified') {
            throw new AuraHandledException('Your mentor has verified this, so it stays. Ask your mentor to change it.');
        }
        delete as system found;
        return getProfile();
    }

    // ------------------------------------------------------------------ helpers

    private static List<AchievementRow> achievementRows(Id sid) {
        List<AchievementRow> rows = new List<AchievementRow>();
        for (Student_Achievement__c a : [
            SELECT Id, Achievement_Type__c, Title__c, Organization__c, Description__c, Achievement_URL__c,
                   Start_Date__c, End_Date__c, Verification_Status__c, Verification_Notes__c
            FROM Student_Achievement__c WHERE Student_Profile__c = :sid
            ORDER BY Achievement_Type__c, CreatedDate DESC
        ]) {
            AchievementRow r = new AchievementRow();
            r.achievementId = a.Id;
            r.type = a.Achievement_Type__c;
            r.title = a.Title__c;
            r.organization = a.Organization__c;
            r.description = a.Description__c;
            r.url = a.Achievement_URL__c;
            r.startDate = a.Start_Date__c;
            r.endDate = a.End_Date__c;
            r.status = a.Verification_Status__c;
            r.notes = a.Verification_Status__c == 'Rejected' ? a.Verification_Notes__c : null;
            r.canRemove = a.Verification_Status__c != 'Verified';
            rows.add(r);
        }
        return rows;
    }

    /**
     * Mentors open these links, so only ordinary web addresses are accepted. "github.com/x"
     * becomes "https://github.com/x"; anything else (javascript:, file:, plain text) gives null.
     */
    @TestVisible
    private static String cleanUrl(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        String v = value.trim();
        if (!Pattern.matches('(?i)^https?://.*', v)) {
            v = 'https://' + v;
        }
        return v.length() <= 255 && Pattern.matches('(?i)^https?://[a-z0-9-]+(\\.[a-z0-9-]+)+(:[0-9]{1,5})?([/?#][^\\s<>"]*)?$', v)
            ? v : null;
    }

    private static Id ownId() {
        Id sid = PortalController.ownProfileId();
        if (sid == null) {
            throw new AuraHandledException('This page is only for student accounts.');
        }
        return sid;
    }

    private static Student_Profile__c load(Id sid) {
        return [
            SELECT Id, Name, USN__c, Branch__c, Mentor__c, Graduation_Year__c, CGPA__c, CGPA_Status__c, CGPA_Notes__c,
                   Active_Backlogs__c, Personal_Email__c, LinkedIn_URL__c, GitHub_URL__c, Target_Job_Role__c, Track__c
            FROM Student_Profile__c WHERE Id = :sid
        ];
    }
}
