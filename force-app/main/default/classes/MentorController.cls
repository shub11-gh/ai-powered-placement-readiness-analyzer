/**
 * Mentor workspace (Task-1 FR-23): assigned mentees, the evidence verification queue
 * and AI plan reviews. Every method is limited to students whose Mentor__c is the
 * current user, so a mentor can never act on someone else's mentees.
 *
 * Runs without sharing because the checks below are explicit; the mentor also gets
 * edit sharing on each mentee's profile (ReadinessTriggerHandler.shareWithMentor)
 * so they can open the records normally.
 */
public without sharing class MentorController {

    public class MenteeRow {
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String usn { get; set; }
        @AuraEnabled public String branch { get; set; }
        @AuraEnabled public String role { get; set; }
        @AuraEnabled public Decimal score { get; set; }
        @AuraEnabled public String band { get; set; }
        @AuraEnabled public Decimal coverage { get; set; }
        @AuraEnabled public Integer overdueActions { get; set; }
        @AuraEnabled public Integer completedActions { get; set; }
        @AuraEnabled public Integer totalActions { get; set; }
        @AuraEnabled public Integer pendingItems { get; set; }
    }

    public class EvidenceItem {
        @AuraEnabled public Id recordId { get; set; }
        @AuraEnabled public String kind { get; set; }        // Skill | Achievement | CGPA
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public String studentName { get; set; }
        @AuraEnabled public String title { get; set; }
        @AuraEnabled public String detail { get; set; }
        @AuraEnabled public Decimal proficiency { get; set; }
        @AuraEnabled public Decimal cgpa { get; set; }
        @AuraEnabled public String source { get; set; }
        @AuraEnabled public String evidenceUrl { get; set; }
    }

    public class PlanReview {
        @AuraEnabled public Id analysisId { get; set; }
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public String studentName { get; set; }
        @AuraEnabled public String role { get; set; }
        @AuraEnabled public Date analysisDate { get; set; }
        @AuraEnabled public String recommendations { get; set; }
        @AuraEnabled public String roadmap { get; set; }
    }

    public class Overview {
        @AuraEnabled public List<MenteeRow> mentees { get; set; }
        @AuraEnabled public List<EvidenceItem> queue { get; set; }
        @AuraEnabled public List<PlanReview> plans { get; set; }
        @AuraEnabled public Integer atRiskCount { get; set; }
    }

    @AuraEnabled
    public static Overview getOverview() {
        Overview o = new Overview();
        o.mentees = new List<MenteeRow>();
        o.queue = new List<EvidenceItem>();
        o.plans = new List<PlanReview>();
        o.atRiskCount = 0;

        Map<Id, MenteeRow> byId = new Map<Id, MenteeRow>();
        for (Student_Profile__c s : [
            SELECT Id, Name, USN__c, Branch__c, Target_Job_Role__c, Readiness_Role__c,
                   Readiness_Score__c, Readiness_Band__c, Readiness_Coverage__c,
                   CGPA__c, CGPA_Status__c, Active_Backlogs__c, Graduation_Year__c
            FROM Student_Profile__c
            WHERE Mentor__c = :UserInfo.getUserId()
            ORDER BY Readiness_Score__c ASC NULLS FIRST, Name
        ]) {
            MenteeRow m = new MenteeRow();
            m.studentId = s.Id;
            m.name = s.Name;
            m.usn = s.USN__c;
            m.branch = s.Branch__c;
            m.role = s.Readiness_Role__c != null ? s.Readiness_Role__c : s.Target_Job_Role__c;
            m.score = s.Readiness_Score__c;
            m.band = String.isBlank(s.Readiness_Band__c) ? ReadinessScoringService.BAND_NOT_ASSESSED : s.Readiness_Band__c;
            m.coverage = s.Readiness_Coverage__c;
            m.overdueActions = 0;
            m.completedActions = 0;
            m.totalActions = 0;
            m.pendingItems = 0;
            byId.put(s.Id, m);
            o.mentees.add(m);
            if (m.band == 'At Risk') {
                o.atRiskCount++;
            }
            if (PortalController.cgpaStatusOf(s) == PortalController.CGPA_PENDING) {
                EvidenceItem e = new EvidenceItem();
                e.recordId = s.Id;
                e.kind = 'CGPA';
                e.studentId = s.Id;
                e.studentName = s.Name;
                e.title = 'CGPA ' + s.CGPA__c;
                e.cgpa = s.CGPA__c;
                Integer backlogs = s.Active_Backlogs__c == null ? 0 : s.Active_Backlogs__c.intValue();
                e.detail = joinNonBlank(new List<String>{
                    s.USN__c,
                    s.Graduation_Year__c == null ? null : 'Graduates in ' + s.Graduation_Year__c.intValue(),
                    backlogs == 0 ? 'No active backlogs' : backlogs == 1 ? '1 active backlog' : backlogs + ' active backlogs'
                });
                o.queue.add(e);
                m.pendingItems++;
            }
        }
        if (byId.isEmpty()) {
            return o;
        }
        Set<Id> ids = byId.keySet();

        for (Action_Item__c a : [
            SELECT Student_Profile__c, Status__c, Due_Date__c FROM Action_Item__c WHERE Student_Profile__c IN :ids
        ]) {
            MenteeRow m = byId.get(a.Student_Profile__c);
            m.totalActions++;
            if (a.Status__c == ActionPlanService.STATUS_COMPLETED) {
                m.completedActions++;
            } else if (a.Due_Date__c != null && a.Due_Date__c < Date.today()) {
                m.overdueActions++;
            }
        }

        for (Skill__c sk : [
            SELECT Id, Student_Profile__c, Student_Profile__r.Name, Skill_Name__c, Skill_Category__c,
                   Skill_Level__c, Proficiency_Score__c, Evidence_Source__c, Evidence_URL__c, Skill_Description__c
            FROM Skill__c
            WHERE Student_Profile__c IN :ids AND Evidence_Status__c = 'Pending Verification'
            ORDER BY CreatedDate
        ]) {
            EvidenceItem e = new EvidenceItem();
            e.recordId = sk.Id;
            e.kind = 'Skill';
            e.studentId = sk.Student_Profile__c;
            e.studentName = sk.Student_Profile__r.Name;
            e.title = sk.Skill_Name__c;
            e.detail = joinNonBlank(new List<String>{ sk.Skill_Category__c, sk.Skill_Level__c, sk.Skill_Description__c });
            e.proficiency = sk.Proficiency_Score__c;
            e.source = sk.Evidence_Source__c;
            e.evidenceUrl = sk.Evidence_URL__c;
            o.queue.add(e);
            byId.get(sk.Student_Profile__c).pendingItems++;
        }

        for (Student_Achievement__c a : [
            SELECT Id, Student_Profile__c, Student_Profile__r.Name, Title__c, Achievement_Type__c,
                   Organization__c, Achievement_URL__c, Description__c
            FROM Student_Achievement__c
            WHERE Student_Profile__c IN :ids AND Verification_Status__c = 'Pending Verification'
            ORDER BY CreatedDate
        ]) {
            EvidenceItem e = new EvidenceItem();
            e.recordId = a.Id;
            e.kind = 'Achievement';
            e.studentId = a.Student_Profile__c;
            e.studentName = a.Student_Profile__r.Name;
            e.title = a.Title__c;
            e.detail = joinNonBlank(new List<String>{ a.Achievement_Type__c, a.Organization__c, a.Description__c });
            e.evidenceUrl = a.Achievement_URL__c;
            o.queue.add(e);
            byId.get(a.Student_Profile__c).pendingItems++;
        }

        // Only each mentee's latest plan: older plans the student replaced are not reviewed.
        for (AI_Analysis__c ai : PortalController.latestPlansToReview(UserInfo.getUserId())) {
            PlanReview p = new PlanReview();
            p.analysisId = ai.Id;
            p.studentId = ai.Student_Profile__c;
            p.studentName = ai.Student_Profile__r.Name;
            p.role = ai.Job_Role__r.Name;
            p.analysisDate = ai.Analysis_Date__c;
            p.recommendations = ai.Personalised_Recommendations__c;
            p.roadmap = ai.Learning_Roadmap__c;
            o.plans.add(p);
        }
        return o;
    }

    /** Approve (optionally adjusting the proficiency) or reject a skill. Re-scores via the Skill trigger. */
    @AuraEnabled
    public static Overview verifySkill(Id skillId, Boolean approve, Decimal proficiency, String notes) {
        Skill__c sk = [SELECT Id, Student_Profile__c FROM Skill__c WHERE Id = :skillId LIMIT 1];
        assertMentee(sk.Student_Profile__c);
        if (proficiency != null && (proficiency < 0 || proficiency > 100)) {
            throw new AuraHandledException('Proficiency must be between 0 and 100.');
        }
        needReason(approve, notes);
        Skill__c upd = new Skill__c(
            Id = skillId,
            Evidence_Status__c = approve ? 'Verified' : 'Rejected',
            Last_Verified_Date__c = Date.today(),
            Verification_Notes__c = String.isBlank(notes) ? null : notes.left(255)
        );
        if (approve && proficiency != null) {
            upd.Proficiency_Score__c = proficiency;
        }
        update as system upd;
        return getOverview();
    }

    @AuraEnabled
    public static Overview verifyAchievement(Id achievementId, Boolean approve, String notes) {
        Student_Achievement__c a = [SELECT Id, Student_Profile__c FROM Student_Achievement__c WHERE Id = :achievementId LIMIT 1];
        assertMentee(a.Student_Profile__c);
        needReason(approve, notes);
        update as system new Student_Achievement__c(
            Id = achievementId,
            Verification_Status__c = approve ? 'Verified' : 'Rejected',
            Verification_Notes__c = String.isBlank(notes) ? null : notes.trim().left(255)
        );
        return getOverview();
    }

    /** Confirms or refuses the CGPA the mentor was shown. Re-scores via the profile trigger. */
    @AuraEnabled
    public static Overview verifyCgpa(Id studentId, Boolean approve, Decimal cgpa, String notes) {
        assertMentee(studentId);
        needReason(approve, notes);
        Student_Profile__c p = [SELECT Id, CGPA__c FROM Student_Profile__c WHERE Id = :studentId FOR UPDATE];
        if (p.CGPA__c == null || p.CGPA__c != cgpa) {
            throw new AuraHandledException('The student has changed this CGPA. Refresh the page and check it again.');
        }
        update as system new Student_Profile__c(
            Id = studentId,
            CGPA_Status__c = approve ? 'Verified' : 'Rejected',
            CGPA_Notes__c = String.isBlank(notes) ? null : notes.trim().left(255)
        );
        return getOverview();
    }

    /** Human review of the AI plan; the student sees the outcome and comments on their dashboard. */
    @AuraEnabled
    public static Overview reviewPlan(Id analysisId, Boolean approve, String comments) {
        AI_Analysis__c ai = [SELECT Id, Student_Profile__c FROM AI_Analysis__c WHERE Id = :analysisId LIMIT 1];
        assertMentee(ai.Student_Profile__c);
        if (!approve && String.isBlank(comments)) {
            throw new AuraHandledException('Please say what should change.');
        }
        update as system new AI_Analysis__c(
            Id = analysisId,
            Mentor_Review_Status__c = approve ? 'Approved' : 'Changes Requested',
            Mentor_Comments__c = String.isBlank(comments) ? null : comments.left(4000),
            Reviewed_By__c = UserInfo.getUserId(),
            Reviewed_On__c = Datetime.now()
        );
        return getOverview();
    }

    /** The student sees why something was not accepted, so a refusal always needs a reason. */
    private static void needReason(Boolean approve, String notes) {
        if (approve != true && String.isBlank(notes)) {
            throw new AuraHandledException('Give the student a reason, so they know what to correct.');
        }
    }

    private static void assertMentee(Id studentId) {
        if ([SELECT COUNT() FROM Student_Profile__c WHERE Id = :studentId AND Mentor__c = :UserInfo.getUserId()] == 0) {
            throw new AuraHandledException('This student is not one of your mentees.');
        }
    }

    private static String joinNonBlank(List<String> parts) {
        List<String> kept = new List<String>();
        for (String p : parts) {
            if (String.isNotBlank(p)) {
                kept.add(p);
            }
        }
        return String.join(kept, ' · ');
    }
}
