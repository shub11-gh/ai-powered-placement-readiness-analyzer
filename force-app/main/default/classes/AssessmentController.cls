/**
 * Online tests. The server decides everything that affects a mark: which questions belong to
 * the test, when time runs out, how many attempts are left, and which answers are right.
 *
 * Starting a test creates a Test_Attempt__c. A student has MAX_ATTEMPTS per test in any
 * WINDOW_DAYS days; an attempt that is started and never handed in still counts, so the
 * questions cannot be opened just to read them.
 */
public with sharing class AssessmentController {

    public static final Integer MAX_ATTEMPTS = 3;
    public static final Integer WINDOW_DAYS = 30;
    private static final Integer DEFAULT_MINUTES = 15;
    // Covers a slow connection when the page hands in the answers at zero.
    private static final Integer GRACE_SECONDS = 60;
    private static final Set<String> OPTIONS = new Set<String>{ 'A', 'B', 'C', 'D' };

    public class AssessmentInfo {
        @AuraEnabled public Id assessmentId;
        @AuraEnabled public String assessmentName;
        @AuraEnabled public String category;
        @AuraEnabled public Decimal maximumMarks;
        @AuraEnabled public Integer durationMinutes;
        @AuraEnabled public Integer maxAttempts;
        @AuraEnabled public Integer windowDays;
        @AuraEnabled public Integer attemptsLeft;
        @AuraEnabled public Boolean inProgress;
        // When attempts are used up: the day the next one opens.
        @AuraEnabled public Date nextAttemptOn;
    }

    // Data returned to the student interface.
    // Correct answers and explanations are deliberately excluded.
    public class QuestionInfo {
        @AuraEnabled public Id questionId;
        @AuraEnabled public String questionText;
        @AuraEnabled public String optionA;
        @AuraEnabled public String optionB;
        @AuraEnabled public String optionC;
        @AuraEnabled public String optionD;
        @AuraEnabled public Decimal marks;
    }

    public class TestPaper {
        @AuraEnabled public Id attemptId;
        @AuraEnabled public Integer secondsLeft;
        @AuraEnabled public Integer attemptsLeft;
        @AuraEnabled public List<QuestionInfo> questions;
    }

    public class SubmissionResult {
        @AuraEnabled public Decimal marksObtained;
        @AuraEnabled public Decimal maximumMarks;
        @AuraEnabled public Decimal percentage;
        @AuraEnabled public Integer correctAnswers;
        @AuraEnabled public Integer totalQuestions;
        @AuraEnabled public Integer attemptsLeft;
        @AuraEnabled public Id resultId;
    }

    // ------------------------------------------------------------------ list of tests

    /** Active tests with the student's remaining attempts. Not cached: attempts change. */
    @AuraEnabled
    public static List<AssessmentInfo> getActiveAssessments() {
        List<Student_Profile__c> own = [
            SELECT Id FROM Student_Profile__c WHERE Student_User__c = :UserInfo.getUserId() LIMIT 1
        ];
        Map<Id, List<Test_Attempt__c>> byTest = new Map<Id, List<Test_Attempt__c>>();
        if (!own.isEmpty()) {
            for (Test_Attempt__c t : recentAttempts(own[0].Id, null)) {
                if (!byTest.containsKey(t.Assessment__c)) {
                    byTest.put(t.Assessment__c, new List<Test_Attempt__c>());
                }
                byTest.get(t.Assessment__c).add(t);
            }
        }

        List<AssessmentInfo> results = new List<AssessmentInfo>();
        for (Assessment__c a : [
            SELECT Id, Name, Assessment_Category__c, Maximum_Marks__c, Duration_Minutes__c
            FROM Assessment__c
            WHERE Is_Active__c = true
            WITH USER_MODE
            ORDER BY Name
        ]) {
            List<Test_Attempt__c> attempts = byTest.containsKey(a.Id) ? byTest.get(a.Id) : new List<Test_Attempt__c>();
            AssessmentInfo info = new AssessmentInfo();
            info.assessmentId = a.Id;
            info.assessmentName = a.Name;
            info.category = a.Assessment_Category__c;
            info.maximumMarks = a.Maximum_Marks__c;
            info.durationMinutes = minutesFor(a);
            info.maxAttempts = MAX_ATTEMPTS;
            info.windowDays = WINDOW_DAYS;
            info.attemptsLeft = Math.max(0, MAX_ATTEMPTS - attempts.size());
            info.inProgress = openAttempt(attempts) != null;
            info.nextAttemptOn = info.attemptsLeft > 0 ? null : nextAttemptOn(attempts);
            results.add(info);
        }
        return results;
    }

    // ------------------------------------------------------------------ taking a test

    /** Starts the clock and returns the questions, or returns to a test that is still open. */
    @AuraEnabled
    public static TestPaper startAssessment(Id assessmentId) {
        if (assessmentId == null) {
            throw new AuraHandledException('Please select an assessment.');
        }
        List<Assessment__c> found = [
            SELECT Id, Is_Active__c, Duration_Minutes__c
            FROM Assessment__c
            WHERE Id = :assessmentId
            WITH USER_MODE
            LIMIT 1
        ];
        if (found.isEmpty() || !found[0].Is_Active__c) {
            throw new AuraHandledException('Assessment not found or inactive.');
        }
        List<QuestionInfo> questions = questionsOf(assessmentId);
        if (questions.isEmpty()) {
            throw new AuraHandledException('No active questions are available for this assessment.');
        }

        // Locks the profile, so two tabs cannot start two attempts at the same moment.
        Id studentId = lockOwnProfile();
        List<Test_Attempt__c> attempts = recentAttempts(studentId, assessmentId);
        Test_Attempt__c attempt = openAttempt(attempts);
        Integer used = attempts.size();
        if (attempt == null) {
            if (used >= MAX_ATTEMPTS) {
                throw new AuraHandledException('You have used all ' + MAX_ATTEMPTS + ' attempts for this test. '
                    + 'You can take it again from ' + nextAttemptOn(attempts).format() + '.');
            }
            Datetime now = Datetime.now();
            attempt = new Test_Attempt__c(
                Student_Profile__c = studentId,
                Assessment__c = assessmentId,
                Started_On__c = now,
                Expires_On__c = now.addMinutes(minutesFor(found[0]))
            );
            insert as system attempt;
            used++;
        }

        TestPaper paper = new TestPaper();
        paper.attemptId = attempt.Id;
        Long millisLeft = attempt.Expires_On__c.getTime() - Datetime.now().getTime();
        paper.secondsLeft = Math.max(0, (millisLeft / 1000).intValue());
        paper.attemptsLeft = Math.max(0, MAX_ATTEMPTS - used);
        paper.questions = questions;
        return paper;
    }

    /** Marks an attempt. Questions left out count as wrong, so a test can be handed in when time runs out. */
    @AuraEnabled
    public static SubmissionResult submitAssessment(Id attemptId, Map<Id, String> submittedAnswers) {
        if (attemptId == null || submittedAnswers == null) {
            throw new AuraHandledException('Assessment and answers are required.');
        }
        Id studentId = lockOwnProfile();
        List<Test_Attempt__c> found = [
            SELECT Id, Assessment__c, Expires_On__c, Submitted_On__c,
                   Assessment__r.Is_Active__c, Assessment__r.Maximum_Marks__c
            FROM Test_Attempt__c
            WHERE Id = :attemptId AND Student_Profile__c = :studentId
            WITH SYSTEM_MODE
        ];
        if (found.isEmpty()) {
            throw new AuraHandledException('This test attempt could not be found. Please start the test again.');
        }
        Test_Attempt__c attempt = found[0];
        if (attempt.Submitted_On__c != null) {
            throw new AuraHandledException('This test has already been submitted.');
        }
        if (Datetime.now() > attempt.Expires_On__c.addSeconds(GRACE_SECONDS)) {
            throw new AuraHandledException('The time for this test has ended, so it can no longer be submitted.');
        }
        if (attempt.Assessment__c == null || !attempt.Assessment__r.Is_Active__c) {
            throw new AuraHandledException('Assessment not found or inactive.');
        }

        // System mode on purpose: students have no access to the answer key
        // (Correct_Option__c is left out of the Placement Student permission set),
        // so it is read only here, on the server, to mark the attempt.
        Map<Id, Assessment_Question__c> questions = new Map<Id, Assessment_Question__c>([
            SELECT Id, Correct_Option__c, Marks__c
            FROM Assessment_Question__c
            WHERE Assessment__c = :attempt.Assessment__c
            AND Is_Active__c = true
            WITH SYSTEM_MODE
        ]);
        for (Id questionId : submittedAnswers.keySet()) {
            if (!questions.containsKey(questionId)) {
                throw new AuraHandledException('Submitted answers do not match the assessment questions.');
            }
            String answer = submittedAnswers.get(questionId);
            if (String.isNotBlank(answer) && !OPTIONS.contains(answer)) {
                throw new AuraHandledException('An invalid answer was submitted.');
            }
        }

        Decimal marksObtained = 0;
        Decimal maximumMarks = 0;
        Integer correctAnswers = 0;
        for (Assessment_Question__c q : questions.values()) {
            maximumMarks += q.Marks__c;
            String answer = submittedAnswers.get(q.Id);
            if (String.isNotBlank(answer) && answer == q.Correct_Option__c) {
                marksObtained += q.Marks__c;
                correctAnswers++;
            }
        }
        if (maximumMarks == 0 || maximumMarks != attempt.Assessment__r.Maximum_Marks__c) {
            throw new AuraHandledException('Question marks must add up to the assessment maximum marks.');
        }

        Assessment_Result__c result = new Assessment_Result__c(
            Student_Profile__c = studentId,
            Assessment__c = attempt.Assessment__c,
            Marks_Obtained__c = marksObtained,
            Attempt_Date__c = Date.today()
        );
        insert as system result;
        update as system new Test_Attempt__c(Id = attempt.Id, Submitted_On__c = Datetime.now());

        SubmissionResult response = new SubmissionResult();
        response.marksObtained = marksObtained;
        response.maximumMarks = maximumMarks;
        response.percentage = (marksObtained / maximumMarks) * 100;
        response.correctAnswers = correctAnswers;
        response.totalQuestions = questions.size();
        response.attemptsLeft = Math.max(0, MAX_ATTEMPTS - recentAttempts(studentId, attempt.Assessment__c).size());
        response.resultId = result.Id;
        return response;
    }

    // ------------------------------------------------------------------ helpers

    private static List<QuestionInfo> questionsOf(Id assessmentId) {
        List<QuestionInfo> results = new List<QuestionInfo>();
        for (Assessment_Question__c q : [
            SELECT Id, Question_Text__c, Option_A__c, Option_B__c, Option_C__c, Option_D__c, Marks__c
            FROM Assessment_Question__c
            WHERE Assessment__c = :assessmentId
            AND Is_Active__c = true
            WITH USER_MODE
            ORDER BY Question_Order__c ASC
        ]) {
            QuestionInfo info = new QuestionInfo();
            info.questionId = q.Id;
            info.questionText = q.Question_Text__c;
            info.optionA = q.Option_A__c;
            info.optionB = q.Option_B__c;
            info.optionC = q.Option_C__c;
            info.optionD = q.Option_D__c;
            info.marks = q.Marks__c;
            results.add(info);
        }
        return results;
    }

    private static Id lockOwnProfile() {
        List<Student_Profile__c> profiles = [
            SELECT Id FROM Student_Profile__c
            WHERE Student_User__c = :UserInfo.getUserId()
            LIMIT 2
            FOR UPDATE
        ];
        if (profiles.size() != 1) {
            throw new AuraHandledException('Your student profile is not linked to this Salesforce user.');
        }
        return profiles[0].Id;
    }

    /** Attempts in the current window, newest first. All tests when assessmentId is null. */
    private static List<Test_Attempt__c> recentAttempts(Id studentId, Id assessmentId) {
        Datetime since = Datetime.now().addDays(-WINDOW_DAYS);
        List<Test_Attempt__c> out = new List<Test_Attempt__c>();
        for (Test_Attempt__c t : [
            SELECT Id, Assessment__c, Started_On__c, Expires_On__c, Submitted_On__c
            FROM Test_Attempt__c
            WHERE Student_Profile__c = :studentId AND Started_On__c > :since
            WITH SYSTEM_MODE
            ORDER BY Started_On__c DESC
        ]) {
            if (assessmentId == null || t.Assessment__c == assessmentId) {
                out.add(t);
            }
        }
        return out;
    }

    private static Test_Attempt__c openAttempt(List<Test_Attempt__c> attempts) {
        for (Test_Attempt__c t : attempts) {
            if (t.Submitted_On__c == null && t.Expires_On__c > Datetime.now()) {
                return t;
            }
        }
        return null;
    }

    /** The oldest attempt that counts leaves the window on this day. */
    private static Date nextAttemptOn(List<Test_Attempt__c> attempts) {
        Integer oldest = Math.min(MAX_ATTEMPTS, attempts.size()) - 1;
        return attempts[oldest].Started_On__c.addDays(WINDOW_DAYS).date();
    }

    private static Integer minutesFor(Assessment__c a) {
        return a.Duration_Minutes__c == null || a.Duration_Minutes__c <= 0
            ? DEFAULT_MINUTES : a.Duration_Minutes__c.intValue();
    }
}
