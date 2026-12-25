/**
 * Resume upload and AI skill extraction (Task-1 FR-05).
 *
 * The student uploads a PDF to their profile; ResumeParseJob sends it to Gemini, which
 * returns skills, projects, internships and certifications as JSON. They are saved as
 * "Pending Verification": they do not raise the readiness score until the mentor verifies
 * them in the Mentor Dashboard (pending achievements count half, as in the scoring rules).
 */
public without sharing class ResumeService {

    public static final String STATUS_PROCESSING = 'Processing';
    public static final String STATUS_COMPLETED = 'Completed';
    public static final String STATUS_FAILED = 'Failed';
    public static final String SOURCE = 'Resume (AI)';
    private static final Integer MAX_BYTES = 4 * 1024 * 1024;
    private static final Integer MAX_SKILLS = 15;
    private static final Integer MAX_ACHIEVEMENTS = 8;

    private static final Set<String> CATEGORIES = new Set<String>{
        'Programming', 'Data Structures and Algorithms', 'Database', 'Aptitude', 'Communication',
        'Problem Solving', 'Cloud Computing', 'Software Testing', 'Data Analytics'
    };
    private static final Set<String> LEVELS = new Set<String>{ 'Beginner', 'Intermediate', 'Advanced', 'Expert' };
    private static final Set<String> ACHIEVEMENT_TYPES = new Set<String>{ 'Project', 'Internship', 'Certification' };

    public class ResumeStatus {
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String message { get; set; }
        @AuraEnabled public List<String> extractedSkills { get; set; }
        @AuraEnabled public List<String> extractedAchievements { get; set; }
    }

    @AuraEnabled
    public static ResumeStatus startResumeAnalysis(Id studentId, Id contentDocumentId) {
        Id sid = resolveStudent(studentId);
        // The file must be attached to this student's own profile, so nobody can feed in
        // someone else's document.
        if (contentDocumentId == null || [SELECT COUNT() FROM ContentDocumentLink
                WHERE ContentDocumentId = :contentDocumentId AND LinkedEntityId = :sid] == 0) {
            throw new AuraHandledException('Upload the resume on this page and try again.');
        }
        // One AI read at a time: a second upload while the first is still being read would
        // only waste a call.
        Student_Profile__c current = [SELECT Resume_Status__c, LastModifiedDate FROM Student_Profile__c WHERE Id = :sid];
        if (current.Resume_Status__c == STATUS_PROCESSING && current.LastModifiedDate > Datetime.now().addMinutes(-10)) {
            throw new AuraHandledException('Your last resume is still being read. Please wait a minute and refresh.');
        }
        List<ContentVersion> versions = [
            SELECT Id, FileType, ContentSize FROM ContentVersion
            WHERE ContentDocumentId = :contentDocumentId AND IsLatest = true LIMIT 1
        ];
        if (versions.isEmpty()) {
            throw new AuraHandledException('Uploaded file not found.');
        }
        if (versions[0].FileType != 'PDF') {
            throw new AuraHandledException('Please upload your resume as a PDF.');
        }
        if (versions[0].ContentSize > MAX_BYTES) {
            throw new AuraHandledException('The resume is larger than 4 MB. Please upload a smaller PDF.');
        }
        update as system new Student_Profile__c(
            Id = sid,
            Resume_Status__c = STATUS_PROCESSING,
            Resume_Message__c = 'Reading your resume with AI...',
            Resume_Document_Id__c = contentDocumentId
        );
        System.enqueueJob(new ResumeParseJob(sid, contentDocumentId));
        return getResumeStatus(sid);
    }

    @AuraEnabled
    public static ResumeStatus getResumeStatus(Id studentId) {
        Id sid = resolveStudent(studentId);
        Student_Profile__c p = [SELECT Resume_Status__c, Resume_Message__c FROM Student_Profile__c WHERE Id = :sid];
        ResumeStatus r = new ResumeStatus();
        r.status = p.Resume_Status__c;
        r.message = p.Resume_Message__c;
        r.extractedSkills = new List<String>();
        r.extractedAchievements = new List<String>();
        for (Skill__c sk : [SELECT Skill_Name__c, Evidence_Status__c FROM Skill__c
                            WHERE Student_Profile__c = :sid AND Evidence_Source__c = :SOURCE ORDER BY Skill_Name__c]) {
            r.extractedSkills.add(sk.Skill_Name__c + ' (' + sk.Evidence_Status__c + ')');
        }
        // Description__c is a long text field, which SOQL cannot filter on, so the check is done here.
        for (Student_Achievement__c a : [SELECT Title__c, Achievement_Type__c, Verification_Status__c, Description__c
                                         FROM Student_Achievement__c WHERE Student_Profile__c = :sid ORDER BY Title__c]) {
            if (a.Description__c == null || !a.Description__c.startsWith('From resume')) continue;
            r.extractedAchievements.add(a.Achievement_Type__c + ': ' + a.Title__c + ' (' + a.Verification_Status__c + ')');
        }
        return r;
    }

    // ------------------------------------------------------------------ background work

    /** Called by ResumeParseJob. Never throws: failures are written to the profile. */
    public static void parse(Id studentId, Id contentDocumentId) {
        try {
            ContentVersion cv = [
                SELECT VersionData FROM ContentVersion
                WHERE ContentDocumentId = :contentDocumentId AND IsLatest = true LIMIT 1
            ];
            String reply = GeminiService.generateFromDocument(PROMPT, EncodingUtil.base64Encode(cv.VersionData));
            Integer[] counts = save(studentId, reply);
            update as system new Student_Profile__c(
                Id = studentId,
                Resume_Status__c = STATUS_COMPLETED,
                Resume_Message__c = ('Found ' + counts[0] + ' new skills and ' + counts[1] +
                    ' projects/internships/certifications. Your mentor will verify them before they count fully.').left(255)
            );
        } catch (Exception e) {
            update as system new Student_Profile__c(
                Id = studentId,
                Resume_Status__c = STATUS_FAILED,
                Resume_Message__c = ('Could not read the resume: ' + e.getMessage()).left(255)
            );
        }
    }

    @TestVisible
    private static final String PROMPT =
        'You are reading a student\'s resume for a campus placement readiness system. ' +
        'Extract technical and soft skills, projects, internships and certifications. ' +
        'Do not return the student\'s name, email, phone number, address or any other personal details. ' +
        'Only include skills the resume actually shows; do not guess. Reply with JSON only, no markdown, in this shape: ' +
        '{"skills":[{"name":"","category":"","level":"","proficiency":0,"evidence":""}],' +
        '"achievements":[{"type":"","title":"","organization":""}]} ' +
        'category must be one of: Programming, Data Structures and Algorithms, Database, Aptitude, Communication, ' +
        'Problem Solving, Cloud Computing, Software Testing, Data Analytics. ' +
        'level must be one of: Beginner, Intermediate, Advanced, Expert. ' +
        'proficiency is your 0-100 estimate from the evidence. evidence is under 20 words quoting what shows the skill. ' +
        'type must be one of: Project, Internship, Certification. At most 15 skills and 8 achievements.';

    /** Saves new skills and achievements as Pending Verification. Returns [skills added, achievements added]. */
    @TestVisible
    private static Integer[] save(Id studentId, String reply) {
        Integer first = reply.indexOf('{');
        Integer last = reply.lastIndexOf('}');
        if (first < 0 || last <= first) {
            throw new CalloutException('the AI reply was not JSON.');
        }
        Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(reply.substring(first, last + 1));

        Set<String> knownSkills = new Set<String>();
        for (Skill__c sk : [SELECT Skill_Name__c FROM Skill__c WHERE Student_Profile__c = :studentId]) {
            knownSkills.add(sk.Skill_Name__c == null ? '' : sk.Skill_Name__c.trim().toLowerCase());
        }
        Set<String> knownTitles = new Set<String>();
        for (Student_Achievement__c a : [SELECT Title__c FROM Student_Achievement__c WHERE Student_Profile__c = :studentId]) {
            knownTitles.add(a.Title__c == null ? '' : a.Title__c.trim().toLowerCase());
        }

        List<Skill__c> skills = new List<Skill__c>();
        List<Object> rawSkills = (List<Object>) root.get('skills');
        for (Object o : rawSkills == null ? new List<Object>() : rawSkills) {
            Map<String, Object> m = (Map<String, Object>) o;
            String name = str(m.get('name')).left(80);
            String category = str(m.get('category'));
            if (String.isBlank(name) || !CATEGORIES.contains(category) || knownSkills.contains(name.toLowerCase())) {
                continue;
            }
            knownSkills.add(name.toLowerCase());
            Decimal proficiency = toDecimal(m.get('proficiency'));
            String level = str(m.get('level'));
            skills.add(new Skill__c(
                Student_Profile__c = studentId,
                Name = name,
                Skill_Name__c = name,
                Skill_Category__c = category,
                Skill_Level__c = LEVELS.contains(level) ? level : null,
                Proficiency_Score__c = proficiency == null ? null : Math.max(0.0, Math.min(100.0, proficiency)),
                Skill_Description__c = str(m.get('evidence')).left(255),
                Evidence_Source__c = SOURCE,
                Evidence_Status__c = 'Pending Verification'
            ));
            if (skills.size() == MAX_SKILLS) {
                break;
            }
        }

        List<Student_Achievement__c> achievements = new List<Student_Achievement__c>();
        List<Object> rawAch = (List<Object>) root.get('achievements');
        for (Object o : rawAch == null ? new List<Object>() : rawAch) {
            Map<String, Object> m = (Map<String, Object>) o;
            String title = str(m.get('title')).left(80);
            String type = str(m.get('type'));
            if (String.isBlank(title) || !ACHIEVEMENT_TYPES.contains(type) || knownTitles.contains(title.toLowerCase())) {
                continue;
            }
            knownTitles.add(title.toLowerCase());
            achievements.add(new Student_Achievement__c(
                Student_Profile__c = studentId,
                Name = title,
                Title__c = title,
                Achievement_Type__c = type,
                Organization__c = str(m.get('organization')).left(80),
                Description__c = 'From resume (AI extracted)',
                Verification_Status__c = 'Pending Verification'
            ));
            if (achievements.size() == MAX_ACHIEVEMENTS) {
                break;
            }
        }

        insert as system skills;
        insert as system achievements;
        return new Integer[]{ skills.size(), achievements.size() };
    }

    private static String str(Object v) {
        return v == null ? '' : String.valueOf(v).trim();
    }

    private static Decimal toDecimal(Object v) {
        try {
            return v == null ? null : Decimal.valueOf(String.valueOf(v));
        } catch (Exception e) {
            return null;
        }
    }

    /** Same access rule as the rest of the portal (PortalController.resolveStudent). */
    private static Id resolveStudent(Id requestedId) {
        return PortalController.resolveStudent(requestedId);
    }
}
