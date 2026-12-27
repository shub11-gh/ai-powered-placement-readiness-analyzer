@IsTest
private class PlacementControllersTest {

    private class GeminiMock implements HttpCalloutMock {
        private final Integer status;
        GeminiMock(Integer status) {
            this.status = status;
        }
        public HttpResponse respond(HttpRequest request) {
            String plan = JSON.serialize(new Map<String, Object>{
                'recommendations' => new List<Object>{
                    new Map<String, Object>{ 'skill' => 'SQL', 'priority' => 'High',
                        'action' => 'Practise joins', 'resource' => 'SQLZoo' }
                },
                'roadmap' => new List<Object>{
                    new Map<String, Object>{ 'week' => 1, 'goal' => 'Joins', 'topics' => 'INNER, LEFT',
                        'practice' => '10 problems', 'outcome' => 'Comfortable with joins' }
                }
            });
            HttpResponse res = new HttpResponse();
            res.setStatusCode(status);
            res.setBody(status == 200
                ? JSON.serialize(new Map<String, Object>{
                    'steps' => new List<Object>{
                        new Map<String, Object>{ 'type' => 'model_output',
                            'content' => new List<Object>{ new Map<String, Object>{ 'type' => 'text', 'text' => plan } } }
                    }
                  })
                : '{"error":"bad request"}');
            return res;
        }
    }

    @TestSetup
    static void setup() {
        Student_Profile__c s = new Student_Profile__c(
            Name = 'Dashboard Student', USN__c = 'R23DASH001', Email__c = 'dash@example.com',
            Profile_Status__c = 'Incomplete', CGPA__c = 8.5, Branch__c = 'Computer Science and Engineering',
            Target_Job_Role__c = 'Software Developer', Student_User__c = UserInfo.getUserId()
        );
        insert s;

        Assessment__c a = new Assessment__c(Name = 'Java Basics', Assessment_Category__c = 'Programming',
            Maximum_Marks__c = 10, Is_Active__c = true);
        insert a;
        insert new Assessment_Result__c(Student_Profile__c = s.Id, Assessment__c = a.Id,
            Marks_Obtained__c = 9, Attempt_Date__c = Date.today());

        insert new Skill__c(Student_Profile__c = s.Id, Name = 'Java', Skill_Name__c = 'Java',
            Skill_Category__c = 'Programming', Proficiency_Score__c = 80,
            Evidence_Status__c = 'Verified', Last_Verified_Date__c = Date.today());

        Job_Role__c role = new Job_Role__c(Name = 'Software Developer', Is_Active__c = true);
        insert role;
        insert new List<Role_Skill_Requirement__c>{
            new Role_Skill_Requirement__c(Job_Role__c = role.Id, Required_Skill_Name__c = 'Java',
                Skill_Category__c = 'Programming', Minimum_Proficiency__c = 70, Is_Mandatory__c = true),
            new Role_Skill_Requirement__c(Job_Role__c = role.Id, Required_Skill_Name__c = 'SQL',
                Skill_Category__c = 'Database', Minimum_Proficiency__c = 60, Is_Mandatory__c = true)
        };
    }

    private static Student_Profile__c student() {
        return [SELECT Id FROM Student_Profile__c WHERE USN__c = 'R23DASH001'];
    }

    @IsTest
    static void studentDashboardShowsBreakdownTrendAndGaps() {
        StudentDashboardController.DashboardData d = StudentDashboardController.getDashboardData();

        Assert.areEqual('Dashboard Student', d.studentName);
        Assert.isNotNull(d.readinessScore);
        Assert.areEqual('Software Developer', d.readinessRole);
        Assert.areEqual('target', d.readinessRoleSource);
        Assert.areEqual(90.0, d.assessmentAverage, 'Average of percentages, not raw marks');
        Assert.areEqual(6, d.dimensions.size());
        Assert.isFalse(d.gaps.isEmpty());
        Assert.isTrue(d.gaps.size() <= 4);
        Assert.isFalse(d.trend.isEmpty());

        StudentDashboardController.DimensionRow coding = d.dimensions[0];
        Assert.areEqual('coding', coding.code);
        // 0.7 x 90 + 0.3 x 80 = 87, above the Software Developer benchmark of 75
        Assert.areEqual(87.0, coding.score);
        Assert.isTrue(coding.meetsBenchmark);
    }

    @IsTest
    static void studentDashboardRequiresLinkedProfile() {
        update new Student_Profile__c(Id = student().Id, Student_User__c = null);
        try {
            StudentDashboardController.getDashboardData();
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void coordinatorDashboardCountsBands() {
        insert new Student_Profile__c(Name = 'New Student', USN__c = 'R23DASH002',
            Email__c = 'new@example.com', Profile_Status__c = 'Incomplete');

        CoordinatorDashboardController.DashboardData d = CoordinatorDashboardController.getDashboardData();

        Assert.areEqual(2, d.totalStudents);
        Assert.areEqual(1, d.notAssessedStudents);
        Assert.areEqual(1, d.readyStudents + d.improvementStudents);
        Assert.areEqual(1, d.bandCounts.get('Not Assessed'));
        Assert.isTrue(d.averageReadiness > 0);
    }

    @IsTest
    static void provisionalStudentsAreNeitherOnTrackNorNeedingSupport() {
        Student_Profile__c s = new Student_Profile__c(Name = 'Thin Evidence', USN__c = 'R23DASH003',
            Email__c = 'thin@example.com', Profile_Status__c = 'Incomplete',
            Target_Job_Role__c = 'Software Developer');
        insert s;
        insert new Assessment_Result__c(Student_Profile__c = s.Id,
            Assessment__c = [SELECT Id FROM Assessment__c WHERE Name = 'Java Basics' LIMIT 1].Id,
            Marks_Obtained__c = 10, Attempt_Date__c = Date.today());

        CoordinatorDashboardController.DashboardData d = CoordinatorDashboardController.getDashboardData();

        Assert.areEqual(2, d.totalStudents);
        Assert.areEqual(1, d.bandCounts.get(ReadinessScoringService.BAND_PROVISIONAL));
        Assert.areEqual(1, d.readyStudents + d.improvementStudents, 'Only the fully banded student');
    }

    @IsTest
    static void skillGapAnalysisGeneratesAiPlanInBackground() {
        Test.setMock(HttpCalloutMock.class, new GeminiMock(200));

        Test.startTest();
        SkillGapAnalysisController.AnalysisResponse r = SkillGapAnalysisController.analyzeStudent(student().Id);
        Test.stopTest(); // runs RecommendationJob

        Assert.areEqual(2, r.totalRequirements);
        Assert.areEqual(1, r.matchedSkills);
        Assert.areEqual(1, r.missingSkills);

        SkillGapAnalysisController.AiPlanStatus status =
            SkillGapAnalysisController.getAiPlanStatus(r.analysisRecordId);
        Assert.areEqual('Completed', status.status);
        Assert.isTrue(status.recommendations.contains('SQL [High priority]'));
        Assert.isTrue(status.roadmap.startsWith('Week 1: Joins'));
    }

    @IsTest
    static void failedAiCallIsRecordedAsFailed() {
        Test.setMock(HttpCalloutMock.class, new GeminiMock(400));

        Test.startTest();
        SkillGapAnalysisController.AnalysisResponse r = SkillGapAnalysisController.analyzeStudent(student().Id);
        Test.stopTest();

        SkillGapAnalysisController.AiPlanStatus status =
            SkillGapAnalysisController.getAiPlanStatus(r.analysisRecordId);
        Assert.areEqual('Failed', status.status, 'Failure must be saved, not rolled back');
        Assert.isTrue(status.errorDetails.contains('HTTP 400'));
    }

    @IsTest
    static void studentCannotAnalyseAnotherStudent() {
        Student_Profile__c other = new Student_Profile__c(Name = 'Other', USN__c = 'R23DASH003',
            Email__c = 'other@example.com', Profile_Status__c = 'Incomplete',
            Target_Job_Role__c = 'Software Developer');
        insert other;
        try {
            SkillGapAnalysisController.analyzeStudent(other.Id);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void skillGapNeedsTargetRole() {
        update new Student_Profile__c(Id = student().Id, Target_Job_Role__c = 'Not Decided');
        try {
            SkillGapAnalysisController.analyzeStudent(student().Id);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }
}
