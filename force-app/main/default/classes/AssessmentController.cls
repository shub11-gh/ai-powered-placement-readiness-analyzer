
public with sharing class AssessmentController {

    public class AssessmentInfo {
        @AuraEnabled public Id assessmentId;
        @AuraEnabled public String assessmentName;
        @AuraEnabled public String category;
        @AuraEnabled public Decimal maximumMarks;
        @AuraEnabled public Decimal durationMinutes;
    }

    @AuraEnabled(cacheable=true)
    public static List<AssessmentInfo> getActiveAssessments() {

        List<AssessmentInfo> results = new List<AssessmentInfo>();

        for (Assessment__c a : [
            SELECT Id, Name, Assessment_Category__c,
                   Maximum_Marks__c, Duration_Minutes__c
            FROM Assessment__c
            WHERE Is_Active__c = true
            WITH USER_MODE
            ORDER BY Name
        ]) {
            AssessmentInfo info = new AssessmentInfo();
            info.assessmentId = a.Id;
            info.assessmentName = a.Name;
            info.category = a.Assessment_Category__c;
            info.maximumMarks = a.Maximum_Marks__c;
            info.durationMinutes = a.Duration_Minutes__c;

            results.add(info);
        }

        return results;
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
        @AuraEnabled public Decimal questionOrder;
    }

    @AuraEnabled(cacheable=true)
    public static List<QuestionInfo> getAssessmentQuestions(Id assessmentId) {

        if (assessmentId == null) {
            throw new AuraHandledException('Please select an assessment.');
        }

        List<Assessment__c> selectedAssessments = [
            SELECT Id, Is_Active__c
            FROM Assessment__c
            WHERE Id = :assessmentId
            WITH USER_MODE
            LIMIT 1
        ];

        if (selectedAssessments.isEmpty() ||
            !selectedAssessments[0].Is_Active__c) {
            throw new AuraHandledException(
                'Assessment not found or inactive.'
            );
        }

        List<QuestionInfo> results = new List<QuestionInfo>();

        for (Assessment_Question__c q : [
            SELECT Id, Question_Text__c,
                   Option_A__c, Option_B__c,
                   Option_C__c, Option_D__c,
                   Marks__c, Question_Order__c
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
            info.questionOrder = q.Question_Order__c;

            results.add(info);
        }

        return results;
    }

    public class SubmissionResult {
        @AuraEnabled public Decimal marksObtained;
        @AuraEnabled public Decimal maximumMarks;
        @AuraEnabled public Decimal percentage;
        @AuraEnabled public Integer correctAnswers;
        @AuraEnabled public Integer totalQuestions;
        @AuraEnabled public Id resultId;
    }

    @AuraEnabled
    public static SubmissionResult submitAssessment(
        Id assessmentId,
        Map<Id, String> submittedAnswers
    ) {
        if (assessmentId == null || submittedAnswers == null ||
            submittedAnswers.isEmpty()) {
            throw new AuraHandledException(
                'Assessment and answers are required.'
            );
        }

        List<Student_Profile__c> profiles = [
            SELECT Id
            FROM Student_Profile__c
            WHERE Student_User__c = :UserInfo.getUserId()
            WITH USER_MODE
            LIMIT 2
        ];

        if (profiles.size() != 1) {
            throw new AuraHandledException(
                'Your student profile is not linked to this Salesforce user.'
            );
        }

        List<Assessment__c> assessments = [
            SELECT Id, Is_Active__c, Maximum_Marks__c
            FROM Assessment__c
            WHERE Id = :assessmentId
            WITH USER_MODE
            LIMIT 1
        ];

        if (assessments.isEmpty() ||
            !assessments[0].Is_Active__c) {
            throw new AuraHandledException(
                'Assessment not found or inactive.'
            );
        }

        // System mode on purpose: students have no access to the answer key
        // (Correct_Option__c is left out of the Placement Student permission set),
        // so it is read only here, on the server, to mark the attempt.
        List<Assessment_Question__c> questions = [
            SELECT Id, Correct_Option__c, Marks__c
            FROM Assessment_Question__c
            WHERE Assessment__c = :assessmentId
            AND Is_Active__c = true
            WITH SYSTEM_MODE
        ];

        if (questions.isEmpty() ||
            questions.size() != submittedAnswers.size()) {
            throw new AuraHandledException(
                'Submitted answers do not match the assessment questions.'
            );
        }

        Decimal marksObtained = 0;
        Decimal maximumMarks = 0;
        Integer correctAnswers = 0;

        for (Assessment_Question__c q : questions) {

            if (!submittedAnswers.containsKey(q.Id)) {
                throw new AuraHandledException(
                    'Please answer every question.'
                );
            }

            String answer = submittedAnswers.get(q.Id);

            if (!new Set<String>{'A', 'B', 'C', 'D'}.contains(answer)) {
                throw new AuraHandledException(
                    'An invalid answer was submitted.'
                );
            }

            maximumMarks += q.Marks__c;

            if (answer == q.Correct_Option__c) {
                marksObtained += q.Marks__c;
                correctAnswers++;
            }
        }

        if (maximumMarks != assessments[0].Maximum_Marks__c) {
            throw new AuraHandledException(
                'Question marks must add up to the assessment maximum marks.'
            );
        }

        Assessment_Result__c result = new Assessment_Result__c(
            Student_Profile__c = profiles[0].Id,
            Assessment__c = assessmentId,
            Marks_Obtained__c = marksObtained,
            Attempt_Date__c = Date.today()
        );

        insert as system result;

        SubmissionResult response = new SubmissionResult();
        response.marksObtained = marksObtained;
        response.maximumMarks = maximumMarks;
        response.percentage =
            (marksObtained / maximumMarks) * 100;
        response.correctAnswers = correctAnswers;
        response.totalQuestions = questions.size();
        response.resultId = result.Id;

        return response;
    }


}
