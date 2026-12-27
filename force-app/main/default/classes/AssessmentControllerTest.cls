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

    private static void assertRefused(Id attemptId, Map<Id, String> submission) {
        try {
            AssessmentController.submitAssessment(attemptId, submission);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    private static void assertCannotStart(Id assessmentId) {
        try {
            AssessmentController.startAssessment(assessmentId);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void questionsAreOrderedAndHaveNoAnswerKey() {
        AssessmentController.TestPaper paper = AssessmentController.startAssessment(quiz().Id);
        Assert.areEqual(2, paper.questions.size());
        Assert.areEqual('Which clause filters groups?', paper.questions[0].questionText);
        Assert.isTrue(paper.secondsLeft > 590 && paper.secondsLeft <= 600, 'Ten minutes on the clock');
        // QuestionInfo has no answer property; make sure nothing leaks through serialisation either.
        Assert.isFalse(JSON.serialize(paper).containsIgnoreCase('correct'));
    }

    @IsTest
    static void submissionIsMarkedOnTheServerAndRescoresTheStudent() {
        Test.startTest();
        Id attemptId = AssessmentController.startAssessment(quiz().Id).attemptId;
        AssessmentController.SubmissionResult r =
            AssessmentController.submitAssessment(attemptId, answers('A', 'C'));
        Test.stopTest();

        Assert.areEqual(5, r.marksObtained);
        Assert.areEqual(10, r.maximumMarks);
        Assert.areEqual(50, r.percentage);
        Assert.areEqual(1, r.correctAnswers);
        Assert.areEqual(2, r.totalQuestions);
        Assert.areEqual(2, r.attemptsLeft);
        Assert.isNotNull([SELECT Submitted_On__c FROM Test_Attempt__c WHERE Id = :attemptId].Submitted_On__c);

        Student_Profile__c s = [SELECT Readiness_Score__c, Readiness_Band__c FROM Student_Profile__c WHERE USN__c = 'R23QUIZ01'];
        Assert.areEqual(50.0, s.Readiness_Score__c, 'Only SQL is assessed, at 50%');
        Assert.areEqual('Developing', s.Readiness_Band__c);
    }

    @IsTest
    static void unansweredQuestionsCountAsWrong() {
        Id attemptId = AssessmentController.startAssessment(quiz().Id).attemptId;
        Id second = [SELECT Id FROM Assessment_Question__c WHERE Question_Order__c = 2].Id;
        AssessmentController.SubmissionResult r =
            AssessmentController.submitAssessment(attemptId, new Map<Id, String>{ second => 'B' });
        Assert.areEqual(5, r.marksObtained);
        Assert.areEqual(1, r.correctAnswers);
        Assert.areEqual(2, r.totalQuestions);
    }

    @IsTest
    static void comingBackContinuesTheSameAttempt() {
        AssessmentController.TestPaper first = AssessmentController.startAssessment(quiz().Id);
        Assert.isTrue(AssessmentController.getActiveAssessments()[0].inProgress);
        AssessmentController.TestPaper again = AssessmentController.startAssessment(quiz().Id);
        Assert.areEqual(first.attemptId, again.attemptId);
        Assert.areEqual(1, [SELECT COUNT() FROM Test_Attempt__c]);
    }

    @IsTest
    static void lateSubmissionsAreRefused() {
        Id attemptId = AssessmentController.startAssessment(quiz().Id).attemptId;
        update new Test_Attempt__c(Id = attemptId, Expires_On__c = Datetime.now().addMinutes(-5));
        assertRefused(attemptId, answers('A', 'B'));
        Assert.areEqual(0, [SELECT COUNT() FROM Assessment_Result__c]);
        // The unfinished attempt still counts.
        Assert.areEqual(2, AssessmentController.getActiveAssessments()[0].attemptsLeft);
    }

    @IsTest
    static void anAttemptIsSubmittedOnlyOnce() {
        Id attemptId = AssessmentController.startAssessment(quiz().Id).attemptId;
        AssessmentController.submitAssessment(attemptId, answers('A', 'B'));
        assertRefused(attemptId, answers('A', 'B'));
        Assert.areEqual(1, [SELECT COUNT() FROM Assessment_Result__c]);
    }

    @IsTest
    static void attemptsAreLimitedUntilTheWindowPasses() {
        Id quizId = quiz().Id;
        Id studentId = [SELECT Id FROM Student_Profile__c LIMIT 1].Id;
        List<Test_Attempt__c> used = new List<Test_Attempt__c>();
        for (Integer i = 1; i <= AssessmentController.MAX_ATTEMPTS; i++) {
            Datetime started = Datetime.now().addDays(-i);
            used.add(new Test_Attempt__c(Student_Profile__c = studentId, Assessment__c = quizId,
                Started_On__c = started, Expires_On__c = started.addMinutes(10), Submitted_On__c = started.addMinutes(5)));
        }
        insert used;

        AssessmentController.AssessmentInfo info = AssessmentController.getActiveAssessments()[0];
        Assert.areEqual(0, info.attemptsLeft);
        Assert.areEqual(used[used.size() - 1].Started_On__c.addDays(AssessmentController.WINDOW_DAYS).date(), info.nextAttemptOn);
        assertCannotStart(quizId);

        // The oldest attempt leaves the window: one attempt opens again.
        update new Test_Attempt__c(Id = used[used.size() - 1].Id,
            Started_On__c = Datetime.now().addDays(-AssessmentController.WINDOW_DAYS - 1));
        Assert.areEqual(1, AssessmentController.getActiveAssessments()[0].attemptsLeft);
        Assert.isNotNull(AssessmentController.startAssessment(quizId).attemptId);
    }

    @IsTest
    static void rejectsBadSubmissions() {
        Id attemptId = AssessmentController.startAssessment(quiz().Id).attemptId;
        Assessment__c old = [SELECT Id FROM Assessment__c WHERE Name = 'Old Quiz'];
        Assessment_Question__c foreign = new Assessment_Question__c(Assessment__c = old.Id, Question_Text__c = 'Other test',
            Option_A__c = '1', Option_B__c = '2', Option_C__c = '3', Option_D__c = '4',
            Correct_Option__c = 'A', Marks__c = 10, Question_Order__c = 1, Is_Active__c = true);
        insert foreign;

        assertRefused(attemptId, null);
        assertRefused(null, new Map<Id, String>());
        assertRefused(attemptId, new Map<Id, String>{ foreign.Id => 'A' });
        Id firstQuestion = [SELECT Id FROM Assessment_Question__c WHERE Assessment__c = :quiz().Id LIMIT 1].Id;
        assertRefused(attemptId, new Map<Id, String>{ firstQuestion => 'E' });
        assertCannotStart(null);
        assertCannotStart(old.Id);
        Assert.areEqual(0, [SELECT COUNT() FROM Assessment_Result__c]);
    }

    @IsTest
    static void takingATestNeedsALinkedProfile() {
        Id attemptId = AssessmentController.startAssessment(quiz().Id).attemptId;
        update new Student_Profile__c(Id = [SELECT Id FROM Student_Profile__c LIMIT 1].Id, Student_User__c = null);
        assertCannotStart(quiz().Id);
        assertRefused(attemptId, answers('A', 'B'));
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
