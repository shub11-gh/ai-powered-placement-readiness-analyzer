@IsTest
private class ResumeServiceTest {

    private class GeminiMock implements HttpCalloutMock {
        private final Integer status;
        GeminiMock(Integer status) {
            this.status = status;
        }
        public HttpResponse respond(HttpRequest request) {
            // The request must carry the PDF as an Interactions API "document" input.
            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(request.getBody());
            List<Object> input = (List<Object>) body.get('input');
            Map<String, Object> doc = (Map<String, Object>) input[1];
            Assert.areEqual('document', doc.get('type'));
            Assert.areEqual('application/pdf', doc.get('mime_type'));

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

    private static Id upload(String fileName) {
        Id sid = [SELECT Id FROM Student_Profile__c LIMIT 1].Id;
        ContentVersion cv = new ContentVersion(Title = fileName, PathOnClient = fileName,
            VersionData = Blob.valueOf('%PDF-1.4 sample resume'), FirstPublishLocationId = sid);
        insert cv;
        return [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
    }

    @IsTest
    static void extractedSkillsArePendingUntilTheMentorVerifies() {
        Id docId = upload('resume.pdf');
        Test.setMock(HttpCalloutMock.class, new GeminiMock(200));

        Test.startTest();
        ResumeService.ResumeStatus started = ResumeService.startResumeAnalysis(null, docId);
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
        Id docId = upload('resume.pdf');
        Test.setMock(HttpCalloutMock.class, new GeminiMock(400));
        Test.startTest();
        ResumeService.startResumeAnalysis(null, docId);
        Test.stopTest();
        ResumeService.ResumeStatus r = ResumeService.getResumeStatus(null);
        Assert.areEqual('Failed', r.status);
        Assert.isTrue(r.message.contains('HTTP 400'));
    }

    @IsTest
    static void onlyPdfsAreAccepted() {
        Id docId = upload('resume.txt');
        try {
            ResumeService.startResumeAnalysis(null, docId);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void promptAsksForNoPersonalDetails() {
        Assert.isTrue(ResumeService.PROMPT.contains('Do not return the student\'s name'));
    }
}
