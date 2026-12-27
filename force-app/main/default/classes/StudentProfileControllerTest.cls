/** The student's profile page: saving details, the CGPA check, and what may be added or removed. */
@IsTest
private class StudentProfileControllerTest {

    @TestSetup
    static void setup() {
        insert new Student_Profile__c(Name = 'Profile Student', USN__c = 'R23PROF01', Email__c = 'profile@example.com',
            Profile_Status__c = 'Incomplete', Target_Job_Role__c = 'Software Developer', CGPA__c = 8,
            Graduation_Year__c = Date.today().year(), Student_User__c = UserInfo.getUserId());
    }

    private static Student_Profile__c me() {
        return [SELECT Id, CGPA__c, CGPA_Status__c, CGPA_Notes__c, Active_Backlogs__c, GitHub_URL__c, LinkedIn_URL__c,
                       Target_Job_Role__c FROM Student_Profile__c WHERE USN__c = 'R23PROF01'];
    }

    private static StudentProfileController.ProfilePage save(Decimal cgpa, String github, String role) {
        return StudentProfileController.saveDetails(Date.today().year(), cgpa, 2, null, 'linkedin.com/in/profile-student', github, role);
    }

    @IsTest
    static void detailsAreSavedTogether() {
        StudentProfileController.ProfilePage p = StudentProfileController.getProfile();
        Assert.areEqual('Profile Student', p.name);
        Assert.areEqual(PortalController.CGPA_PENDING, p.cgpaStatus);
        Assert.isFalse(p.roleOptions.contains('Not Decided'));

        p = save(8, 'octocat', 'Data Analyst');
        Assert.areEqual('Data Analyst', p.targetRole);
        Student_Profile__c s = me();
        Assert.areEqual('https://github.com/octocat', s.GitHub_URL__c);
        Assert.areEqual('https://www.linkedin.com/in/profile-student', s.LinkedIn_URL__c);
        Assert.areEqual(2, s.Active_Backlogs__c);
    }

    @IsTest
    static void badDetailsAreRefused() {
        Integer refused = 0;
        try { save(11, null, 'Data Analyst'); } catch (AuraHandledException e) { refused++; }
        try { save(8, 'not a user', 'Data Analyst'); } catch (AuraHandledException e) { refused++; }
        try { save(8, null, 'Astronaut'); } catch (AuraHandledException e) { refused++; }
        Assert.areEqual(3, refused);
        Assert.areEqual('Software Developer', me().Target_Job_Role__c, 'Nothing was saved');
    }

    @IsTest
    static void aChangedCgpaIsCheckedAgain() {
        update as system new Student_Profile__c(Id = me().Id, CGPA_Status__c = 'Verified');
        save(8.00, null, 'Data Analyst');
        Assert.areEqual('Verified', me().CGPA_Status__c, 'Saving the same CGPA keeps the check');

        update as system new Student_Profile__c(Id = me().Id, CGPA_Status__c = 'Rejected', CGPA_Notes__c = 'Check it');
        Assert.areEqual('Check it', StudentProfileController.getProfile().cgpaNotes, 'The student sees the reason');
        StudentProfileController.ProfilePage p = save(7.6, null, 'Data Analyst');
        Assert.areEqual(PortalController.CGPA_PENDING, p.cgpaStatus);
        Assert.isNull(me().CGPA_Notes__c);
    }

    @IsTest
    static void foundationStudentsKeepTheirRole() {
        update as system new Student_Profile__c(Id = me().Id, Track__c = 'Foundation');
        StudentProfileController.ProfilePage p = save(8, null, null);
        Assert.isTrue(p.foundation);
        Assert.areEqual('Software Developer', me().Target_Job_Role__c);
    }

    @IsTest
    static void achievementsWaitForTheMentor() {
        StudentProfileController.ProfilePage p = StudentProfileController.addAchievement('Project', '  Exam   App ', null,
            'github.com/octocat/app', 'A small app.', Date.today().addDays(-30), Date.today());
        Assert.areEqual(1, p.achievements.size());
        StudentProfileController.AchievementRow a = p.achievements[0];
        Assert.areEqual('Exam App', a.title);
        Assert.areEqual('https://github.com/octocat/app', a.url);
        Assert.areEqual('Pending Verification', a.status);

        Integer refused = 0;
        try { StudentProfileController.addAchievement('Project', 'exam app', null, null, null, null, null); }
            catch (AuraHandledException e) { refused++; }
        try { StudentProfileController.addAchievement('Internship', 'Intern', null, null, null, null, null); }
            catch (AuraHandledException e) { refused++; }
        try { StudentProfileController.addAchievement('Award', '', 'x', 'javascript:alert(1)', null, Date.today().addDays(5), Date.today()); }
            catch (AuraHandledException e) { refused++; }
        Assert.areEqual(3, refused, 'Duplicate, missing organization, bad values');

        Assert.areEqual(0, StudentProfileController.removeAchievement(a.achievementId).achievements.size());
    }

    @IsTest
    static void verifiedAchievementsStayAndReasonsAreShown() {
        Id sid = me().Id;
        Student_Achievement__c ok = new Student_Achievement__c(Student_Profile__c = sid, Name = 'Cert', Title__c = 'Cert',
            Achievement_Type__c = 'Certification', Verification_Status__c = 'Verified');
        Student_Achievement__c no = new Student_Achievement__c(Student_Profile__c = sid, Name = 'Old', Title__c = 'Old',
            Achievement_Type__c = 'Project', Verification_Status__c = 'Rejected', Verification_Notes__c = 'Link is broken');
        insert as system new List<Student_Achievement__c>{ ok, no };
        for (StudentProfileController.AchievementRow r : StudentProfileController.getProfile().achievements) {
            Assert.areEqual(r.achievementId == no.Id, r.canRemove);
            Assert.areEqual(r.achievementId == no.Id ? 'Link is broken' : null, r.notes);
        }
        try {
            StudentProfileController.removeAchievement(ok.Id);
            Assert.fail('Verified items stay');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void skillsUseTheSameRulesAsSetup() {
        StudentProfileController.ProfilePage p = StudentProfileController.addSkill('Java', 'Programming', 'Advanced');
        Assert.areEqual(1, p.skills.size());
        update as system new Skill__c(Id = p.skills[0].skillId, Evidence_Status__c = 'Rejected', Verification_Notes__c = 'Add a project');
        p = StudentProfileController.getProfile();
        Assert.areEqual('Add a project', p.skills[0].notes);
        Assert.areEqual(0, StudentProfileController.removeSkill(p.skills[0].skillId).skills.size());
    }

    @IsTest
    static void onlyWebLinksAreAccepted() {
        Assert.areEqual('https://a.example.com/x?y=1', StudentProfileController.cleanUrl(' https://a.example.com/x?y=1 '));
        Assert.isNull(StudentProfileController.cleanUrl('javascript:alert(1)'));
        Assert.isNull(StudentProfileController.cleanUrl('my project'));
        Assert.isNull(StudentProfileController.cleanUrl(null));
    }

    @IsTest
    static void staffHaveNoProfilePage() {
        update as system new Student_Profile__c(Id = me().Id, Student_User__c = null);
        try {
            StudentProfileController.getProfile();
            Assert.fail('Students only');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }
}
