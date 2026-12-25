@IsTest
private class AssessmentControllerTest {

    @TestSetup
    static void setup() {
        insert new Student_Profile__c(Name = 'Quiz Student', USN__c = 'R23QUIZ01', Email__c = 'quiz@example.com',
            Profile_Status__c = 'Incomplete', Target_Job_Role__c = 'Software Developer',
            Student_User__c = UserInfo.getUserId());

        Assessment__c a = new Assessment__c(Name = 'SQL Quiz', Assessment_Category__c = 'DBMS and SQL',
            Maximum_Marks__c = 10, Duration_Minutes__c = 10, Is_Active__c = true);
        Assessment__c inactive = new Assessment__c(Name = 'Old Quiz', Assessment_Category__c = 'Aptitude',
            Maximum_Marks__c = 10, Is_Active__c = false);
        insert new List<Assessment__c>{ a, inactive };

        insert new List<Assessment_Question__c>{
            new Assessment_Question__c(Assessment__c = a.Id, Question_Text__c = 'Which clause filters groups?',
                Option_A__c = 'HAVING', Option_B__c = 'WHERE', Option_C__c = 'ORDER BY', Option_D__c = 'LIMIT',
                Correct_Option__c = 'A', Marks__c = 5, Question_Order__c = 1, Is_Active__c = true),
            new Assessment_Question__c(Assessment__c = a.Id, Question_Text__c = 'Which join keeps all left rows?',
                Option_A__c = 'INNER', Option_B__c = 'LEFT', Option_C__c = 'CROSS', Option_D__c = 'SELF',
                Correct_Option__c = 'B', Marks__c = 5, Question_Order__c = 2, Is_Active__c = true)
        };
    }

    private static Assessment__c quiz() {
        return [SELECT Id FROM Assessment__c WHERE Name = 'SQL Quiz'];
    }

    private static Map<Id, String> answers(String first, String second) {
        List<Assessment_Question__c> qs = [SELECT Id FROM Assessment_Question__c ORDER BY Question_Order__c];
        return new Map<Id, String>{ qs[0].Id => first, qs[1].Id => second };
    }

    @IsTest
    static void listsOnlyActiveAssessments() {
        List<AssessmentController.AssessmentInfo> list1 = AssessmentController.getActiveAssessments();
        Assert.areEqual(1, list1.size());
        Assert.areEqual('SQL Quiz', list1[0].assessmentName);
    }

    @IsTest
    static void questionsAreOrderedAndHaveNoAnswerKey() {
        List<AssessmentController.QuestionInfo> qs = AssessmentController.getAssessmentQuestions(quiz().Id);
        Assert.areEqual(2, qs.size());
        Assert.areEqual('Which clause filters groups?', qs[0].questionText);
        // QuestionInfo has no answer property; make sure nothing leaks through serialisation either.
        Assert.isFalse(JSON.serialize(qs).containsIgnoreCase('correct'));
    }

    @IsTest
    static void submissionIsMarkedOnTheServerAndRescoresTheStudent() {
        Test.startTest();
        AssessmentController.SubmissionResult r =
            AssessmentController.submitAssessment(quiz().Id, answers('A', 'C'));
        Test.stopTest();

        Assert.areEqual(5, r.marksObtained);
        Assert.areEqual(10, r.maximumMarks);
        Assert.areEqual(50, r.percentage);
        Assert.areEqual(1, r.correctAnswers);
        Assert.areEqual(2, r.totalQuestions);

        Student_Profile__c s = [SELECT Readiness_Score__c, Readiness_Band__c FROM Student_Profile__c WHERE USN__c = 'R23QUIZ01'];
        Assert.areEqual(50.0, s.Readiness_Score__c, 'Only SQL is assessed, at 50%');
        Assert.areEqual('Developing', s.Readiness_Band__c);
    }

    @IsTest
    static void rejectsBadSubmissions() {
        Id quizId = quiz().Id;
        List<Map<Id, String>> bad = new List<Map<Id, String>>{
            null,
            new Map<Id, String>{ [SELECT Id FROM Assessment_Question__c LIMIT 1].Id => 'A' }, // not every question
            answers('A', 'E')                                                               // invalid option
        };
        for (Map<Id, String> submission : bad) {
            try {
                AssessmentController.submitAssessment(quizId, submission);
                Assert.fail('Expected an AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }
        }
        try {
            AssessmentController.getAssessmentQuestions(null);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
        Assessment__c old = [SELECT Id FROM Assessment__c WHERE Name = 'Old Quiz'];
        try {
            AssessmentController.getAssessmentQuestions(old.Id);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Assessment_Result__c]);
    }

    @IsTest
    static void submissionNeedsALinkedProfile() {
        update new Student_Profile__c(Id = [SELECT Id FROM Student_Profile__c LIMIT 1].Id, Student_User__c = null);
        try {
            AssessmentController.submitAssessment(quiz().Id, answers('A', 'B'));
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void linkedStudentBecomesTheOwner() {
        Student_Profile__c p = new Student_Profile__c(Student_User__c = UserInfo.getUserId());
        ReadinessTriggerHandler.assignOwner(new List<Student_Profile__c>{ p }, null);
        Assert.areEqual(UserInfo.getUserId(), p.OwnerId);

        Student_Profile__c unlinked = new Student_Profile__c();
        ReadinessTriggerHandler.assignOwner(new List<Student_Profile__c>{ unlinked }, null);
        Assert.isNull(unlinked.OwnerId);
    }
}
