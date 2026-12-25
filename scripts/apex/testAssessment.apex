
List<AssessmentController.AssessmentInfo> assessments =
    AssessmentController.getActiveAssessments();

System.debug('TOTAL ACTIVE ASSESSMENTS: ' + assessments.size());

if (!assessments.isEmpty()) {

    Id selectedAssessmentId = assessments[0].assessmentId;

    List<AssessmentController.QuestionInfo> questions =
        AssessmentController.getAssessmentQuestions(selectedAssessmentId);

    System.debug('TOTAL QUESTIONS: ' + questions.size());

    for (AssessmentController.QuestionInfo q : questions) {
        System.debug(
            'Question: ' + q.questionText +
            ' | A: ' + q.optionA +
            ' | B: ' + q.optionB +
            ' | C: ' + q.optionC +
            ' | D: ' + q.optionD +
            ' | Marks: ' + q.marks
        );
    }
}
