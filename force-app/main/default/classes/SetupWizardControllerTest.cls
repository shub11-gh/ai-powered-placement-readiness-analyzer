/**
 * First-login setup: both tracks end to end, the checks on each step, the coordinator's
 * reset, and the Foundation rules (no band, no At Risk alert, aptitude baseline on the home page).
 */
@IsTest
private class SetupWizardControllerTest {

    @TestSetup
    static void setup() {
        insert new Student_Profile__c(
            Name = 'Wizard Student', USN__c = 'R23WIZ0001', Email__c = 'wizard@example.com',
            Profile_Status__c = 'Incomplete', Target_Job_Role__c = 'Not Decided',
            Branch__c = 'Computer Science and Engineering', Student_User__c = UserInfo.getUserId()
        );
        Job_Role__c analyst = new Job_Role__c(Name = 'Data Analyst', Is_Active__c = true,
            Role_Description__c = 'Turns data into answers.', Interest_Tags__c = 'Data and Analytics;AI and Machine Learning');
        Job_Role__c dev = new Job_Role__c(Name = 'Software Developer', Is_Active__c = true,
            Role_Description__c = 'Builds applications.', Interest_Tags__c = 'Web Development');
        insert new List<Job_Role__c>{ analyst, dev };
        insert new List<Role_Skill_Requirement__c>{
            new Role_Skill_Requirement__c(Job_Role__c = analyst.Id, Required_Skill_Name__c = 'SQL',
                Skill_Category__c = 'Database', Minimum_Proficiency__c = 60, Is_Mandatory__c = true),
            new Role_Skill_Requirement__c(Job_Role__c = analyst.Id, Required_Skill_Name__c = 'Excel',
                Skill_Category__c = 'Data Analytics', Minimum_Proficiency__c = 50, Is_Mandatory__c = false)
        };
        Assessment__c apt = new Assessment__c(Name = 'Aptitude Check', Assessment_Category__c = 'Aptitude',
            Maximum_Marks__c = 10, Duration_Minutes__c = 15, Is_Active__c = true);
        insert apt;
        insert new Assessment_Question__c(Assessment__c = apt.Id, Question_Text__c = '2 + 2?',
            Option_A__c = '3', Option_B__c = '4', Option_C__c = '5', Option_D__c = '6',
            Correct_Option__c = 'B', Marks__c = 10, Question_Order__c = 1, Is_Active__c = true);
    }

    private static Student_Profile__c me() {
        return [SELECT Id, Setup_Status__c, Setup_Step__c, Track__c, Interests__c, Explore_Roles__c,
                       Consent_Given_On__c, Graduation_Year__c, CGPA__c, Active_Backlogs__c, GitHub_URL__c,
                       LinkedIn_URL__c, Target_Job_Role__c, Readiness_Band__c, Readiness_Score__c
                FROM Student_Profile__c WHERE USN__c = 'R23WIZ0001'];
    }

    private static Integer yearsAhead(Integer n) {
        Date t = Date.today();
        return (t.month() >= 7 ? t.year() + 1 : t.year()) + n;
    }

    @IsTest
    static void newStudentMustFinishSetup() {
        SetupWizardController.Setup s = SetupWizardController.getSetup();
        Assert.isTrue(s.required);
        Assert.areEqual(SetupWizardController.STATUS_NOT_STARTED, s.status);
        Assert.areEqual(1, s.step);
        Assert.areEqual(10, s.interestOptions.size());
    }

    @IsTest
    static void consentIsNeededToContinue() {
        try {
            SetupWizardController.saveConsent(false);
            Assert.fail('Setup cannot continue without consent');
        } catch (AuraHandledException e) {
            Assert.isTrue(true);
        }
        SetupWizardController.Setup s = SetupWizardController.saveConsent(true);
        Assert.isTrue(s.consentGiven);
        Assert.areEqual(2, s.step);
        Assert.areEqual(SetupWizardController.STATUS_IN_PROGRESS, s.status);
    }

    @IsTest
    static void academicDetailsAreChecked() {
        try {
            SetupWizardController.saveAcademic(yearsAhead(1), 11, 0, 'not-an-email', 'example.com/me');
            Assert.fail('Bad values must be refused');
        } catch (AuraHandledException e) {
            Assert.isTrue(true);
        }
        SetupWizardController.Setup s = SetupWizardController.saveAcademic(
            yearsAhead(1), 8.456, null, ' me@example.com ', 'linkedin.com/in/wizard-student/');
        Student_Profile__c p = me();
        Assert.areEqual(8.46, p.CGPA__c);
        Assert.areEqual(0, p.Active_Backlogs__c);
        Assert.areEqual('https://www.linkedin.com/in/wizard-student', p.LinkedIn_URL__c);
        Assert.areEqual(SetupWizardController.TRACK_PLACEMENT, s.suggestedTrack, 'Placements next year');
        Assert.areEqual(3, s.step);
    }

    @IsTest
    static void trackIsSuggestedFromGraduationYear() {
        Date dec = Date.newInstance(2026, 12, 21);
        Assert.areEqual('Foundation', SetupWizardController.suggestTrack(2029, dec), '2nd year');
        Assert.areEqual('Foundation', SetupWizardController.suggestTrack(2030, dec), '1st year');
        Assert.areEqual('Placement', SetupWizardController.suggestTrack(2028, dec), '3rd year');
        Assert.areEqual('Placement', SetupWizardController.suggestTrack(2027, dec), 'Final year');
        Assert.areEqual('Placement', SetupWizardController.suggestTrack(null, dec));
        Assert.areEqual('Placement', SetupWizardController.suggestTrack(2028, Date.newInstance(2027, 7, 1)),
            'A new academic year starts in July');
    }

    @IsTest
    static void foundationTrackEndToEnd() {
        SetupWizardController.saveConsent(true);
        SetupWizardController.saveAcademic(yearsAhead(2), 8, 0, null, null);
        SetupWizardController.saveTrack('Foundation');

        Boolean refused = false;
        try {
            SetupWizardController.saveInterests(new List<String>{ 'Underwater Basket Weaving' });
        } catch (Exception e) {
            refused = true;
        }
        Assert.isTrue(refused, 'Only listed interests; saved instead: ' + me().Interests__c);
        Assert.isNull(me().Interests__c, 'Nothing is saved when an interest is refused');
        SetupWizardController.saveInterests(new List<String>{ 'Data and Analytics', 'Data and Analytics' });
        Assert.areEqual('Data and Analytics', me().Interests__c, 'Duplicates are dropped');

        List<SetupWizardController.RoleCard> roles = SetupWizardController.getRoles();
        Assert.areEqual('Data Analyst', roles[0].name, 'Matching roles come first');
        Assert.areEqual(new List<String>{ 'SQL', 'Excel' }, roles[0].skills, 'Mandatory skills first');

        SetupWizardController.Setup s = SetupWizardController.finishFoundation(new List<String>{ 'Data Analyst' });
        Assert.isFalse(s.required);
        Student_Profile__c p = me();
        Assert.areEqual('Data Analyst', p.Explore_Roles__c);
        Assert.areEqual(SetupWizardController.STATUS_COMPLETED, p.Setup_Status__c);
        Assert.areEqual(ReadinessScoringService.BAND_FOUNDATION, p.Readiness_Band__c, 'Choosing the track re-scores');
        Assert.isNull(p.Readiness_Score__c);
    }

    @IsTest
    static void exploringRolesIsOptionalAndOpen() {
        SetupWizardController.saveTrack('Foundation');
        try {
            SetupWizardController.finishFoundation(new List<String>{ 'Astronaut' });
            Assert.fail('Only real roles');
        } catch (AuraHandledException e) {
            Assert.isTrue(true);
        }
        SetupWizardController.finishFoundation(new List<String>{ 'Data Analyst', 'Software Developer' });
        Assert.areEqual('Data Analyst;Software Developer', me().Explore_Roles__c, 'No limit on roles');
        SetupWizardController.finishFoundation(new List<String>());
        Assert.isNull(me().Explore_Roles__c, 'Skipping is allowed');
    }

    @IsTest
    static void placementTrackEndToEnd() {
        SetupWizardController.saveConsent(true);
        SetupWizardController.saveAcademic(yearsAhead(0), 7.5, 1, null, null);
        SetupWizardController.saveTrack('Placement');

        List<SetupWizardController.SkillRow> skills = SetupWizardController.addSkill('  Java ', 'Programming', 'Intermediate');
        Assert.areEqual(1, skills.size());
        Assert.areEqual('Java', skills[0].name);
        Assert.areEqual('Pending Verification', skills[0].status, 'Self-added skills wait for the mentor');
        try {
            SetupWizardController.addSkill('java', 'Programming', 'Beginner');
            Assert.fail('No duplicates');
        } catch (AuraHandledException e) {
            Assert.isTrue(true);
        }
        Assert.areEqual(60, [SELECT Proficiency_Score__c FROM Skill__c WHERE Id = :skills[0].skillId].Proficiency_Score__c);
        Assert.areEqual(0, SetupWizardController.removeSkill(skills[0].skillId).size());

        Assert.areEqual(5, SetupWizardController.saveSkillsStep().step);
        SetupWizardController.saveGithub('https://github.com/wizard-student/');
        Assert.areEqual('https://github.com/wizard-student', me().GitHub_URL__c);
        Assert.areEqual(1, SetupWizardController.getTests().size(), 'Only active tests with questions');

        SetupWizardController.Setup s = SetupWizardController.finishPlacement('Data Analyst');
        Assert.isFalse(s.required);
        Assert.areEqual('Data Analyst', me().Target_Job_Role__c);
        Assert.areNotEqual(ReadinessScoringService.BAND_FOUNDATION, me().Readiness_Band__c);
    }

    @IsTest
    static void verifiedSkillsCannotBeRemoved() {
        Skill__c sk = new Skill__c(Student_Profile__c = me().Id, Name = 'SQL', Skill_Name__c = 'SQL',
            Skill_Category__c = 'Database', Proficiency_Score__c = 70, Evidence_Status__c = 'Verified',
            Last_Verified_Date__c = Date.today(), Evidence_Source__c = 'Self Reported');
        insert sk;
        Assert.isFalse(SetupWizardController.getSkills()[0].canRemove);
        try {
            SetupWizardController.removeSkill(sk.Id);
            Assert.fail('Verified skills stay');
        } catch (AuraHandledException e) {
            Assert.isTrue(true);
        }
    }

    @IsTest
    static void switchingTrackStartsTheLaterStepsAgain() {
        SetupWizardController.saveTrack('Placement');
        SetupWizardController.saveGithub(null);
        Assert.areEqual(6, me().Setup_Step__c);
        SetupWizardController.saveTrack('Foundation');
        Assert.areEqual(4, me().Setup_Step__c);
    }

    @IsTest
    static void finishingNeedsTheMatchingTrack() {
        SetupWizardController.saveTrack('Foundation');
        try {
            SetupWizardController.finishPlacement('Data Analyst');
            Assert.fail('Placement finish needs the Placement track');
        } catch (AuraHandledException e) {
            Assert.isTrue(true);
        }
    }

    @IsTest
    static void githubAndLinkedInAreRead() {
        Assert.areEqual('octocat', SetupWizardController.githubUser('@octocat'));
        Assert.areEqual('octocat', SetupWizardController.githubUser('www.github.com/octocat'));
        Assert.isNull(SetupWizardController.githubUser('github.com/octocat/repo'));
        Assert.isNull(SetupWizardController.githubUser('-bad name'));
        Assert.areEqual('https://www.linkedin.com/in/abc', SetupWizardController.normaliseLinkedIn('https://in.linkedin.com/in/abc'));
        Assert.isNull(SetupWizardController.normaliseLinkedIn('linkedin.com/company/acme'));
    }

    @IsTest
    static void coordinatorCanResetSetup() {
        SetupWizardController.saveTrack('Placement');
        SetupWizardController.finishPlacement('Data Analyst');
        // The test user has Modify All Data, which counts as coordinator.
        SetupWizardController.resetSetup(me().Id);
        Student_Profile__c p = me();
        Assert.areEqual(SetupWizardController.STATUS_NOT_STARTED, p.Setup_Status__c);
        Assert.areEqual('Data Analyst', p.Target_Job_Role__c, 'Answers are kept');
        Assert.isTrue(SetupWizardController.getSetup().required);
    }

    @IsTest
    static void staffHaveNoSetup() {
        delete [SELECT Id FROM Student_Profile__c];
        Assert.isFalse(SetupWizardController.getSetup().required);
        try {
            SetupWizardController.saveConsent(true);
            Assert.fail('Students only');
        } catch (AuraHandledException e) {
            Assert.isTrue(true);
        }
    }

    @IsTest
    static void foundationStudentsGetNoBandAndNoAlert() {
        Student_Profile__c p = me();
        update new Student_Profile__c(Id = p.Id, Track__c = 'Foundation', Interests__c = 'Data and Analytics',
            Explore_Roles__c = 'Data Analyst', Graduation_Year__c = yearsAhead(2));
        Assessment__c apt = [SELECT Id FROM Assessment__c LIMIT 1];
        Test.startTest();
        insert new Assessment_Result__c(Student_Profile__c = p.Id, Assessment__c = apt.Id,
            Marks_Obtained__c = 2, Attempt_Date__c = Date.today());
        Integer emails = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(0, emails, 'A low aptitude score on Foundation sends no At Risk email');
        p = me();
        Assert.areEqual(ReadinessScoringService.BAND_FOUNDATION, p.Readiness_Band__c);
        Assert.isNull(p.Readiness_Score__c);

        insert new Skill__c(Student_Profile__c = p.Id, Name = 'SQL', Skill_Name__c = 'SQL',
            Skill_Category__c = 'Database', Proficiency_Score__c = 50, Evidence_Status__c = 'Pending Verification',
            Evidence_Source__c = 'Self Reported');
        FoundationController.Home h = FoundationController.getHome();
        Assert.areEqual(1, h.aptitude.size());
        Assert.areEqual(20, h.latestAptitude);
        Assert.isFalse(h.retakeDue, 'Taken today');
        Assert.isNotNull(h.aptitudeTestId);
        Assert.isFalse(h.placementsClose);
        Assert.areEqual(1, h.roles.size());
        Assert.areEqual(1, h.roles[0].have, 'SQL is already listed');

        CoordinatorDashboardController.DashboardData d = CoordinatorDashboardController.getDashboardData();
        Assert.areEqual(1, d.bandCounts.get(ReadinessScoringService.BAND_FOUNDATION));
        Assert.areEqual(0, d.notAssessedStudents, 'Foundation students are not counted as not assessed');
    }

    @IsTest
    static void foundationsShowEachAreaAgainstTheTarget() {
        Student_Profile__c p = me();
        Assessment__c apt = [SELECT Id FROM Assessment__c WHERE Assessment_Category__c = 'Aptitude' LIMIT 1];
        Assessment__c sql = new Assessment__c(Name = 'SQL Basics', Assessment_Category__c = 'DBMS and SQL',
            Maximum_Marks__c = 10, Duration_Minutes__c = 10, Is_Active__c = true);
        insert sql;
        insert new Assessment_Question__c(Assessment__c = sql.Id, Question_Text__c = 'Which clause filters rows?',
            Option_A__c = 'WHERE', Option_B__c = 'ORDER BY', Option_C__c = 'LIMIT', Option_D__c = 'AS',
            Correct_Option__c = 'A', Marks__c = 10, Question_Order__c = 1, Is_Active__c = true);
        insert new List<Assessment_Result__c>{
            new Assessment_Result__c(Student_Profile__c = p.Id, Assessment__c = sql.Id, Marks_Obtained__c = 9, Attempt_Date__c = Date.today()),
            new Assessment_Result__c(Student_Profile__c = p.Id, Assessment__c = apt.Id, Marks_Obtained__c = 3, Attempt_Date__c = Date.today().addDays(-5)),
            new Assessment_Result__c(Student_Profile__c = p.Id, Assessment__c = apt.Id, Marks_Obtained__c = 6, Attempt_Date__c = Date.today())
        };

        FoundationController.Foundations f = FoundationController.getFoundations();
        Assert.areEqual(65, f.target, 'Starts at 65');
        Assert.areEqual(6, f.areas.size());
        Map<String, FoundationController.Area> byCode = new Map<String, FoundationController.Area>();
        for (FoundationController.Area a : f.areas) {
            byCode.put(a.code, a);
        }
        Assert.areEqual(FoundationController.AREA_NO_TEST, byCode.get('programming').status);
        Assert.areEqual(FoundationController.AREA_STRONG, byCode.get('dbms').status);
        Assert.areEqual(90, byCode.get('dbms').score);
        Assert.areEqual(60, byCode.get('aptitude').score, 'Only the latest attempt counts');
        Assert.areEqual(FoundationController.AREA_NEEDS_WORK, byCode.get('aptitude').status);
        Assert.isTrue(byCode.get('aptitude').isNext, 'First area with a test that is not strong yet');
        Assert.isFalse(byCode.get('dbms').isNext);
        Assert.areEqual(1, f.areasMet);
        Assert.isFalse(f.allMet);

        insert new Assessment_Result__c(Student_Profile__c = p.Id, Assessment__c = apt.Id,
            Marks_Obtained__c = 8, Attempt_Date__c = Date.today().addDays(1));
        Assert.isTrue(FoundationController.getFoundations().allMet, 'Areas without a test do not hold a student back');

        List<SetupWizardController.TestRow> tests = SetupWizardController.getTests();
        Assert.areEqual('DBMS and SQL', tests[0].category, 'Basics in foundations order');
    }

    @IsTest
    static void foundationStudentCanMoveToPlacementWhenItIsClose() {
        Student_Profile__c p = me();
        update new Student_Profile__c(Id = p.Id, Track__c = 'Foundation', Setup_Status__c = 'Completed',
            Setup_Step__c = 6, Graduation_Year__c = yearsAhead(1));
        Assert.isTrue(FoundationController.getHome().placementsClose);
        SetupWizardController.Setup s = SetupWizardController.reopenAtTrack();
        Assert.isTrue(s.required);
        Assert.areEqual(3, s.step);
    }
}
