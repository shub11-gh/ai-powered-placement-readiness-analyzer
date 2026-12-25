@IsTest
private class GeminiServiceTest {

    private class MockResponse implements HttpCalloutMock {
        private final List<Integer> statuses;
        private final String body;
        private Integer calls = 0;

        MockResponse(List<Integer> statuses, String body) {
            this.statuses = statuses;
            this.body = body;
        }

        public HttpResponse respond(HttpRequest request) {
            HttpResponse res = new HttpResponse();
            Integer index = Math.min(calls, statuses.size() - 1);
            res.setStatusCode(statuses[index]);
            res.setBody(statuses[index] == 200 ? body : '{"error":"busy"}');
            calls++;
            return res;
        }
    }

    private static final String STEPS_BODY =
        '{"steps":[{"type":"thinking"},{"type":"model_output","content":[{"type":"text","text":"Hello"}]}]}';

    @IsTest
    static void returnsTextFromStepsResponse() {
        Test.setMock(HttpCalloutMock.class, new MockResponse(new List<Integer>{ 200 }, STEPS_BODY));
        Test.startTest();
        String text = GeminiService.generateText('Say hello');
        Test.stopTest();
        Assert.areEqual('Hello', text);
    }

    @IsTest
    static void fallsBackToBackupModelWhenBusy() {
        Test.setMock(HttpCalloutMock.class, new MockResponse(new List<Integer>{ 503, 200 }, STEPS_BODY));
        Test.startTest();
        String text = GeminiService.generateText('Say hello');
        Test.stopTest();
        Assert.areEqual('Hello', text);
    }

    @IsTest
    static void throwsOnHttpError() {
        Test.setMock(HttpCalloutMock.class, new MockResponse(new List<Integer>{ 400 }, ''));
        try {
            GeminiService.generateText('Say hello');
            Assert.fail('Expected a CalloutException');
        } catch (CalloutException e) {
            Assert.isTrue(e.getMessage().contains('HTTP 400'));
        }
    }

    @IsTest
    static void rejectsBlankPrompt() {
        try {
            GeminiService.generateText('  ');
            Assert.fail('Expected a CalloutException');
        } catch (CalloutException e) {
            Assert.isTrue(e.getMessage().contains('empty'));
        }
    }

    @IsTest
    static void readsOutputsShapeAsFallback() {
        String text = GeminiService.extractText('{"outputs":[{"type":"text","text":"From outputs"}]}');
        Assert.areEqual('From outputs', text);
    }

    @IsTest
    static void throwsWhenNoText() {
        Test.setMock(HttpCalloutMock.class, new MockResponse(new List<Integer>{ 200 }, '{"steps":[]}'));
        try {
            GeminiService.generateText('Say hello');
            Assert.fail('Expected a CalloutException');
        } catch (CalloutException e) {
            Assert.isTrue(e.getMessage().contains('no text'));
        }
    }

    @IsTest
    static void parsesJsonPlanIntoReadableText() {
        String reply = '```json\n{"recommendations":[{"skill":"SQL","priority":"High",' +
            '"action":"Practise joins daily","resource":"SQLZoo"}],' +
            '"roadmap":[{"week":1,"goal":"Joins","topics":"INNER, LEFT","practice":"10 problems","outcome":"Comfortable with joins"}]}\n```';
        PlacementRecommendationService.PlanText plan = PlacementRecommendationService.parsePlan(reply);
        Assert.isTrue(plan.recommendations.contains('SQL [High priority]'));
        Assert.isTrue(plan.recommendations.contains('SQLZoo'));
        Assert.isTrue(plan.roadmap.startsWith('Week 1: Joins'));
    }

    @IsTest
    static void rejectsTruncatedPlan() {
        try {
            PlacementRecommendationService.parsePlan('{"recommendations":[{"skill":"SQL"');
            Assert.fail('Expected a CalloutException');
        } catch (CalloutException e) {
            Assert.isNotNull(e.getMessage());
        }
    }

    @IsTest
    static void promptContainsNoStudentName() {
        AI_Analysis__c analysis = new AI_Analysis__c(
            Readiness_Score_Snapshot__c = 55,
            Key_Strengths__c = 'Java (Proficiency: 70)',
            Identified_Skill_Gaps__c = 'SQL | Status: Missing Skill'
        );
        String prompt = PlacementRecommendationService.buildPrompt('Software Developer', analysis);
        Assert.isTrue(prompt.contains('Software Developer'));
        Assert.isTrue(prompt.contains('SQL | Status: Missing Skill'));
        Assert.isFalse(prompt.containsIgnoreCase('Student:'));
    }
}
