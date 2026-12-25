/**
 * Builds the AI improvement plan for one AI_Analysis__c record.
 *
 * Runs inside RecommendationJob (a Queueable that allows callouts), because
 * Salesforce rejects a callout made after DML in the same transaction and
 * SkillGapAnalysisController has just inserted the analysis record.
 *
 * Guardrails (Task-1 FR-20): the prompt carries no name, USN or other
 * personal data, asks for no hiring-probability or salary claims, and the
 * output is stored on the record for review.
 */
public with sharing class PlacementRecommendationService {

    public static final String STATUS_PENDING = 'Pending';
    public static final String STATUS_COMPLETED = 'Completed';
    public static final String STATUS_FAILED = 'Failed';

    /**
     * Never throws: on any error the record is marked Failed with the reason,
     * so the student and the screen see what happened. (Re-throwing here would
     * roll back that update and lose the Failed status.)
     */
    public static void generateRecommendations(Id analysisId) {

        List<AI_Analysis__c> rows = [
            SELECT Id, Student_Profile__c, Job_Role__c,
                   Readiness_Score_Snapshot__c,
                   Key_Strengths__c, Identified_Skill_Gaps__c,
                   Personalised_Recommendations__c, Learning_Roadmap__c,
                   Analysis_Status__c, AI_Provider__c, Error_Details__c
            FROM AI_Analysis__c
            WHERE Id = :analysisId
            WITH SYSTEM_MODE
            LIMIT 1
        ];

        if (rows.isEmpty()) {
            return;
        }

        AI_Analysis__c analysis = rows[0];

        try {
            Job_Role__c jobRole = [
                SELECT Name FROM Job_Role__c
                WHERE Id = :analysis.Job_Role__c
                WITH SYSTEM_MODE
                LIMIT 1
            ];

            String aiResponse = GeminiService.generateText(
                buildPrompt(jobRole.Name, analysis, catalogueText())
            );

            PlanText plan = parsePlan(aiResponse);

            analysis.Personalised_Recommendations__c = fit(
                plan.recommendations,
                AI_Analysis__c.Personalised_Recommendations__c
            );
            analysis.Learning_Roadmap__c = fit(
                plan.roadmap,
                AI_Analysis__c.Learning_Roadmap__c
            );
            analysis.Analysis_Status__c = STATUS_COMPLETED;
            // Human oversight: the mentor reviews every AI plan (Mentor Dashboard).
            analysis.Mentor_Review_Status__c = 'Pending Review';
            analysis.AI_Provider__c = 'Gemini';
            analysis.Error_Details__c = null;

        } catch (Exception e) {
            analysis.Analysis_Status__c = STATUS_FAILED;
            analysis.Error_Details__c = fit(
                e.getMessage(), AI_Analysis__c.Error_Details__c
            );
        }

        // Background job: the student does not own write access to AI fields.
        Database.update(analysis, AccessLevel.SYSTEM_MODE);
    }

    @TestVisible
    private static String buildPrompt(String roleName, AI_Analysis__c analysis) {
        return buildPrompt(roleName, analysis, '');
    }

    /**
     * Grounding (Task-1 FR-17/18): the model may only recommend resources from the
     * institution's curated catalogue, so it cannot invent courses or links.
     */
    @TestVisible
    private static String catalogueText() {
        List<String> lines = new List<String>();
        for (Learning_Resource__c r : [
            SELECT Name, Dimension__c, Resource_Type__c
            FROM Learning_Resource__c
            WHERE Is_Active__c = true
            WITH SYSTEM_MODE
            ORDER BY Dimension__c, Difficulty__c
            LIMIT 60
        ]) {
            lines.add('- ' + r.Name + ' (' +
                ReadinessScoringService.DIMENSION_LABELS.get(r.Dimension__c) + ', ' +
                r.Resource_Type__c + ')');
        }
        return String.join(lines, '\n');
    }

    @TestVisible
    private static String buildPrompt(String roleName, AI_Analysis__c analysis, String catalogue) {
        String grounding = String.isBlank(catalogue) ? '' :
            '\nFor "resource", use the exact title of one item from this approved catalogue, ' +
            'or leave it empty if none fits. Never name any other course or website:\n' + catalogue + '\n';
        return
            'You are a campus placement mentor for engineering students in India. ' +
            'Write a personalised improvement plan for ONE student, using only the data below. ' +
            'Do not invent scores, achievements, courses that do not exist, or company names. ' +
            'Do not predict hiring chances or salaries. Prioritise mandatory skills over optional ones. ' +
            'Reply with JSON only, no markdown, in exactly this shape: ' +
            '{"recommendations":[{"skill":"","priority":"High|Medium|Low","action":"","resource":""}],' +
            '"roadmap":[{"week":1,"goal":"","topics":"","practice":"","outcome":""}]} ' +
            'Give one recommendation per skill gap (at most 8) and exactly 8 roadmap weeks.\n\n' +
            'Target role: ' + roleName + '\n' +
            'Readiness score (0-100): ' + String.valueOf(analysis.Readiness_Score_Snapshot__c) + '\n' +
            'Strengths:\n' + analysis.Key_Strengths__c + '\n' +
            'Skill gaps:\n' + analysis.Identified_Skill_Gaps__c + '\n' +
            grounding;
    }

    public class PlanText {
        public String recommendations;
        public String roadmap;
    }

    /** Turns the model's JSON into readable text for the two long-text fields. */
    @TestVisible
    private static PlanText parsePlan(String aiResponse) {

        String jsonText = aiResponse.trim();
        // Models sometimes wrap JSON in ``` fences despite instructions.
        Integer first = jsonText.indexOf('{');
        Integer last = jsonText.lastIndexOf('}');
        if (first < 0 || last <= first) {
            throw new CalloutException('The AI did not return a plan. Please try again.');
        }
        jsonText = jsonText.substring(first, last + 1);

        Map<String, Object> root;
        try {
            root = (Map<String, Object>) JSON.deserializeUntyped(jsonText);
        } catch (Exception e) {
            throw new CalloutException('The AI returned an incomplete plan. Please try again.');
        }

        List<Object> recs = (List<Object>) root.get('recommendations');
        List<Object> weeks = (List<Object>) root.get('roadmap');
        if (recs == null || weeks == null || weeks.isEmpty()) {
            throw new CalloutException('The AI plan is missing recommendations or a roadmap. Please try again.');
        }

        List<String> recLines = new List<String>();
        Integer n = 1;
        for (Object o : recs) {
            Map<String, Object> r = (Map<String, Object>) o;
            recLines.add(
                String.valueOf(n++) + '. ' + str(r.get('skill')) + ' [' + str(r.get('priority')) + ' priority]\n' +
                '   Action: ' + str(r.get('action')) +
                (String.isBlank(str(r.get('resource'))) ? '' : '\n   Resource: ' + str(r.get('resource')))
            );
        }

        List<String> weekLines = new List<String>();
        for (Object o : weeks) {
            Map<String, Object> w = (Map<String, Object>) o;
            weekLines.add(
                'Week ' + str(w.get('week')) + ': ' + str(w.get('goal')) + '\n' +
                '   Topics: ' + str(w.get('topics')) + '\n' +
                '   Practice: ' + str(w.get('practice')) + '\n' +
                '   Outcome: ' + str(w.get('outcome'))
            );
        }

        PlanText plan = new PlanText();
        plan.recommendations = recLines.isEmpty()
            ? 'No skill gaps to act on. Keep practising and take a fresh assessment.'
            : String.join(recLines, '\n\n');
        plan.roadmap = String.join(weekLines, '\n\n');
        return plan;
    }

    private static String str(Object value) {
        return value == null ? '' : String.valueOf(value).trim();
    }

    /** Truncates text to the field's real length so the update never fails. */
    private static String fit(String value, Schema.SObjectField field) {
        if (value == null) {
            return null;
        }
        Integer max = field.getDescribe().getLength();
        return (max > 0 && value.length() > max) ? value.left(max) : value;
    }
}
