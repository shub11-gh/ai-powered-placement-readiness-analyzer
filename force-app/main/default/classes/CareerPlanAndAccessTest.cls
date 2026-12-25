/**
 * Covers the fixes from the logic review: the Career plan page loads the saved plan,
 * a second press does not start a second AI call, the dashboards load fresh data, and
 * one access rule applies to every module.
 */
@IsTest
private class CareerPlanAndAccessTest {

    private class GeminiMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            String plan = JSON.serialize(new Map<String, Object>{
                'recommendations' => new List<Object>{
                    new Map<String, Object>{ 'skill' => 'SQL', 'priority' => 'High',
                        'action' => 'Practise joins', 'resource' => '' }
                },
                'roadmap' => new List<Object>{
                    new Map<String, Object>{ 'week' => 1, 'goal' => 'Joins', 'topics' => 'INNER, LEFT',
                        'practice' => '10 problems', 'outcome' => 'Comfortable with joins' }
                }
            });
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody(JSON.serialize(new Map<String, Object>{
                'steps' => new List<Object>{
                    new Map<String, Object>{ 'type' => 'model_output',
                        'content' => new List<Object>{ new Map<String, Object>{ 'type' => 'text', 'text' => plan } } }
                }
            }));
            return res;
        }
    }

    @TestSetup
    static void setup() {
        Student_Profile__c s = new Student_Profile__c(
            Name = 'Plan Student', USN__c = 'R23CPLAN01', Email__c = 'cplan@example.com',
            Profile_Status__c = 'Incomplete', Target_Job_Role__c = 'Software Developer',
            Student_User__c = UserInfo.getUserId()
        );
        Student_Profile__c other = new Student_Profile__c(
            Name = 'Someone Else', USN__c = 'R23CPLAN02', Email__c = 'else@example.com',
            Profile_Status__c = 'Incomplete', Target_Job_Role__c = 'Not Decided'
        );
        insert new List<Student_Profile__c>{ s, other };

        Job_Role__c role = new Job_Role__c(Name = 'Software Developer', Is_Active__c = true);
        insert role;
        insert new Role_Skill_Requirement__c(Job_Role__c = role.Id, Required_Skill_Name__c = 'SQL',
            Skill_Category__c = 'Database', Minimum_Proficiency__c = 60, Is_Mandatory__c = true);
    }

    private static Id profileId(String usn) {
        return [SELECT Id FROM Student_Profile__c WHERE USN__c = :usn].Id;
    }

    @IsTest
    static void careerPlanPageShowsTheSavedPlan() {
        SkillGapAnalysisController.CareerPlan before = SkillGapAnalysisController.getCareerPlan(null);
        Assert.isNull(before.latest, 'No plan yet');
        Assert.isNotNull(before.comparison, 'The live comparison is shown straight away');
        Assert.isFalse(before.hasMentor);

        Test.setMock(HttpCalloutMock.class, new GeminiMock());
        Test.startTest();
        SkillGapAnalysisController.analyzeStudent(profileId('R23CPLAN01'));
        Test.stopTest();

        SkillGapAnalysisController.CareerPlan after = SkillGapAnalysisController.getCareerPlan(null);
        Assert.areEqual('Completed', after.latest.status);
        Assert.isTrue(after.latest.recommendations.contains('SQL'));
        Assert.areEqual(Date.today(), after.latest.analysisDate);
    }

    @IsTest
    static void pressingCreateAgainReusesThePlanBeingWritten() {
        Test.setMock(HttpCalloutMock.class, new GeminiMock());
        Test.startTest();
        SkillGapAnalysisController.AnalysisResponse first =
            SkillGapAnalysisController.analyzeStudent(profileId('R23CPLAN01'));
        SkillGapAnalysisController.AnalysisResponse second =
            SkillGapAnalysisController.analyzeStudent(profileId('R23CPLAN01'));
        Test.stopTest();

        Assert.areEqual(first.analysisRecordId, second.analysisRecordId);
        Assert.areEqual(1, [SELECT COUNT() FROM AI_Analysis__c], 'Only one AI call');
    }

    @IsTest
    static void studentWithoutTargetRoleGetsAClearMessage() {
        update new Student_Profile__c(Id = profileId('R23CPLAN01'), Target_Job_Role__c = 'Not Decided');
        SkillGapAnalysisController.CareerPlan cp = SkillGapAnalysisController.getCareerPlan(null);
        Assert.isNull(cp.comparison);
        Assert.isTrue(cp.comparisonError.contains('target job role'));
    }

    @IsTest
    static void dashboardsLoadFreshData() {
        Assert.areEqual('Plan Student', StudentDashboardController.getDashboard().studentName);
        Assert.areEqual(2, CoordinatorDashboardController.getDashboard().totalStudents);
    }

    @IsTest
    static void studentsOnlyEverOpenTheirOwnProfile() {
        Assert.areEqual(profileId('R23CPLAN01'), PortalController.resolveStudent(null));
        try {
            PortalController.resolveStudent(profileId('R23CPLAN02'));
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void staffNeedToBeTheMentorOrACoordinator() {
        // Unlink the running user so they act as staff.
        update new Student_Profile__c(Id = profileId('R23CPLAN01'), Student_User__c = null);

        Profile standard = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User mentor = new User(
            Alias = 'cpmnt', Email = 'cpmentor@example.com', EmailEncodingKey = 'UTF-8',
            LastName = 'Mentor', LanguageLocaleKey = 'en_US', LocaleSidKey = 'en_US',
            ProfileId = standard.Id, TimeZoneSidKey = 'Asia/Kolkata',
            UserName = 'cpmentor' + Datetime.now().getTime() + '@example.com'
        );
        // A user insert must run in its own context to avoid mixed DML with the profile updates.
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert mentor;
            // A real mentor login: this org runs Apex with the user's own object permissions.
            insert new PermissionSetAssignment(AssigneeId = mentor.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'Placement_Mentor'].Id);
        }
        update new Student_Profile__c(Id = profileId('R23CPLAN01'), Mentor__c = mentor.Id);

        // Look the ids up first: the test user has no access to the object itself.
        Id mentee = profileId('R23CPLAN01');
        Id notMine = profileId('R23CPLAN02');
        System.runAs(mentor) {
            Assert.areEqual(mentee, PortalController.resolveStudent(mentee), 'A mentor may open a mentee');
            try {
                PortalController.resolveStudent(notMine);
                Assert.fail('Expected an AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e, 'but not someone else\'s student');
            }
        }
        // The running admin counts as a coordinator and may open anyone.
        Assert.areEqual(notMine, PortalController.resolveStudent(notMine));
    }

    @IsTest
    static void mentorsReviewOnlyTheLatestPlan() {
        Id sid = profileId('R23CPLAN01');
        update new Student_Profile__c(Id = sid, Mentor__c = UserInfo.getUserId());
        Id roleId = [SELECT Id FROM Job_Role__c LIMIT 1].Id;
        AI_Analysis__c older = new AI_Analysis__c(Student_Profile__c = sid, Job_Role__c = roleId,
            Analysis_Date__c = Date.today().addDays(-5), Analysis_Status__c = 'Completed',
            Mentor_Review_Status__c = 'Pending Review');
        insert older;
        Test.setCreatedDate(older.Id, Datetime.now().addDays(-5));
        insert new AI_Analysis__c(Student_Profile__c = sid, Job_Role__c = roleId,
            Analysis_Date__c = Date.today(), Analysis_Status__c = 'Completed',
            Mentor_Review_Status__c = 'Pending Review');

        Assert.areEqual(1, PortalController.latestPlansToReview(UserInfo.getUserId()).size());
        Assert.areEqual(1, PortalController.getCounts().planCount);
    }
}
