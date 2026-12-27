@IsTest
private class ResumeServiceTest {

    private class GeminiMock implements HttpCalloutMock {
        private final Integer status;
        GeminiMock(Integer status) {
            this.status = status;
        }
        public HttpResponse respond(HttpRequest request) {
            // Only cleaned text may reach the AI service: no file, name, USN, email or phone number.
            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(request.getBody());
            Object input = body.get('input');
            Assert.isInstanceOfType(input, String.class);
            String sent = (String) input;
            Assert.isTrue(sent.contains('Built a Flask API'), 'The useful part is sent');
            for (String personal : new List<String>{ 'Resume', 'R23CV0001', 'cv.person@example.com', '98765' }) {
                Assert.isFalse(sent.substringAfter('RESUME TEXT').contains(personal), personal + ' must not be sent');
            }

            String reply = JSON.serialize(new Map<String, Object>{
                'skills' => new List<Object>{
                    new Map<String, Object>{ 'name' => 'Python', 'category' => 'Programming', 'level' => 'Advanced',
                        'proficiency' => 80, 'evidence' => 'Built a Flask API' },
                    new Map<String, Object>{ 'name' => 'SQL', 'category' => 'Database', 'level' => 'Intermediate',
                        'proficiency' => 70, 'evidence' => 'duplicate of an existing skill' },
                    new Map<String, Object>{ 'name' => 'Juggling', 'category' => 'Hobbies', 'level' => 'Expert',
                        'proficiency' => 90, 'evidence' => 'not a valid category' }
                },
                'achievements' => new List<Object>{
                    new Map<String, Object>{ 'type' => 'Internship', 'title' => 'Backend Intern', 'organization' => 'Acme' },
                    new Map<String, Object>{ 'type' => 'Hobby', 'title' => 'Chess club' }
                }
            });
            HttpResponse res = new HttpResponse();
            res.setStatusCode(status);
            res.setBody(status == 200
                ? JSON.serialize(new Map<String, Object>{ 'steps' => new List<Object>{
                    new Map<String, Object>{ 'type' => 'model_output', 'content' => new List<Object>{
                        new Map<String, Object>{ 'type' => 'text', 'text' => reply } } } } })
                : '{"error":"bad"}');
            return res;
        }
    }

    @TestSetup
    static void setup() {
        Student_Profile__c s = new Student_Profile__c(Name = 'Resume Student', USN__c = 'R23CV0001',
            Email__c = 'cv@example.com', Profile_Status__c = 'Incomplete', Target_Job_Role__c = 'Software Developer',
            Student_User__c = UserInfo.getUserId());
        insert s;
        insert new Skill__c(Student_Profile__c = s.Id, Name = 'SQL', Skill_Name__c = 'SQL',
            Skill_Category__c = 'Database', Evidence_Status__c = 'Not Submitted');
    }

    private static final String RESUME_TEXT = 'Resume Student\nUSN: R23CV0001\ncv.person@example.com | +91 98765 43210\n'
        + 'Address: 12 Some Street, Bengaluru 560064\nlinkedin.com/in/resume-student\n'
        + 'Skills: Python, SQL\nProjects (2024 - 2026)\nBuilt a Flask API used by 120 people.\n';

    @IsTest
    static void extractedSkillsArePendingUntilTheMentorVerifies() {
        Test.setMock(HttpCalloutMock.class, new GeminiMock(200));

        Test.startTest();
        ResumeService.ResumeStatus started = ResumeService.startResumeAnalysis(null, RESUME_TEXT);
        Assert.areEqual('Processing', started.status);
        Test.stopTest();

        ResumeService.ResumeStatus done = ResumeService.getResumeStatus(null);
        Assert.areEqual('Completed', done.status);
        Assert.isTrue(done.message.startsWith('Found 1 new skills and 1 '));

        Skill__c py = [SELECT Evidence_Status__c, Evidence_Source__c, Proficiency_Score__c, Skill_Level__c
                       FROM Skill__c WHERE Skill_Name__c = 'Python'];
        Assert.areEqual('Pending Verification', py.Evidence_Status__c);
        Assert.areEqual('Resume (AI)', py.Evidence_Source__c);
        Assert.areEqual(80, py.Proficiency_Score__c);
        Assert.areEqual(1, [SELECT COUNT() FROM Skill__c WHERE Skill_Name__c = 'SQL'], 'Duplicate skipped');
        Assert.areEqual(0, [SELECT COUNT() FROM Skill__c WHERE Skill_Name__c = 'Juggling'], 'Unknown category skipped');

        Student_Achievement__c intern = [SELECT Verification_Status__c, Organization__c FROM Student_Achievement__c];
        Assert.areEqual('Pending Verification', intern.Verification_Status__c);
        Assert.areEqual('Acme', intern.Organization__c);
        Assert.areEqual(1, done.extractedSkills.size());
        Assert.areEqual(1, done.extractedAchievements.size());
    }

    @IsTest
    static void aFailedCallIsShownToTheStudent() {
        Test.setMock(HttpCalloutMock.class, new GeminiMock(400));
        Test.startTest();
        ResumeService.startResumeAnalysis(null, RESUME_TEXT);
        Test.stopTest();
        ResumeService.ResumeStatus r = ResumeService.getResumeStatus(null);
        Assert.areEqual('Failed', r.status);
        Assert.isTrue(r.message.contains('HTTP 400'));
    }

    @IsTest
    static void personalDetailsAreRemovedAndTheRestIsKept() {
        String t = ResumeService.prepareText(null, RESUME_TEXT);
        for (String personal : new List<String>{ 'Student', 'R23CV0001', '@', '98765', 'Some Street', '560064', 'linkedin' }) {
            Assert.isFalse(t.contains(personal), personal + ' should be removed from: ' + t);
        }
        for (String useful : new List<String>{ 'Python, SQL', '2024 - 2026', 'Built a Flask API used by 120 people' }) {
            Assert.isTrue(t.contains(useful), useful + ' should stay in: ' + t);
        }
        Assert.areEqual(t, ResumeService.prepareText(null, t), 'Cleaning twice changes nothing');
    }

    @IsTest
    static void textThatIsTooShortOrTooLongIsRefused() {
        for (String bad : new List<String>{ null, 'Too short', 'a'.repeat(ResumeService.MAX_CHARS + 1) }) {
            try {
                ResumeService.startResumeAnalysis(null, bad);
                Assert.fail('Expected an AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }
        }
    }

    @IsTest
    static void promptAsksForNoPersonalDetails() {
        Assert.isTrue(ResumeService.PROMPT.contains('Do not return the student\'s name'));
    }
}
