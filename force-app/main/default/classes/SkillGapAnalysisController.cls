
public with sharing class SkillGapAnalysisController {

    public class SkillGapItem {
        @AuraEnabled public String requiredSkillName { get; set; }
        @AuraEnabled public String skillCategory { get; set; }
        @AuraEnabled public Decimal requiredProficiency { get; set; }
        @AuraEnabled public Decimal actualProficiency { get; set; }
        @AuraEnabled public Decimal skillGap { get; set; }
        @AuraEnabled public Boolean isMandatory { get; set; }
        @AuraEnabled public Boolean isVerified { get; set; }
        @AuraEnabled public String status { get; set; }
    }

    public class AnalysisResponse {
        @AuraEnabled public String studentName { get; set; }
        @AuraEnabled public String jobRoleName { get; set; }
        @AuraEnabled public Decimal readinessScore { get; set; }
        @AuraEnabled public Integer totalRequirements { get; set; }
        @AuraEnabled public Integer matchedSkills { get; set; }
        @AuraEnabled public Integer missingSkills { get; set; }
        @AuraEnabled public Integer proficiencyGaps { get; set; }
        @AuraEnabled public List<SkillGapItem> skillGaps { get; set; }
        @AuraEnabled public Id analysisRecordId { get; set; }
        public Id studentId;
        public Id jobRoleId;
    }

    /** Live comparison of the student's verified skills with their target role. No records are written. */
    @TestVisible
    private static AnalysisResponse compare(Id studentProfileId) {
        if (studentProfileId == null) {
            throw new AuraHandledException(
                'Student Profile ID is required.'
            );
        }
        // Same access rule as the rest of the portal: own profile, mentee, or coordinator.
        Id allowedId = PortalController.resolveStudent(studentProfileId);
        List<Student_Profile__c> students = [
            SELECT Id, Name, Target_Job_Role__c,
                   Readiness_Score__c
            FROM Student_Profile__c
            WHERE Id = :allowedId
            LIMIT 1
        ];
        if (students.isEmpty()) {
            throw new AuraHandledException(
                'Student profile not found.'
            );
        }
        Student_Profile__c student = students[0];

        if (String.isBlank(student.Target_Job_Role__c) ||
            student.Target_Job_Role__c == 'Not Decided') {
            throw new AuraHandledException(
                'Please select a target job role.'
            );
        }

        List<Job_Role__c> roles = [
            SELECT Id, Name
            FROM Job_Role__c
            WHERE Name = :student.Target_Job_Role__c
              AND Is_Active__c = true
            LIMIT 1
        ];

        if (roles.isEmpty()) {
            throw new AuraHandledException(
                'Active job role not found.'
            );
        }

        Job_Role__c role = roles[0];

        List<Role_Skill_Requirement__c> requirements = [
            SELECT Id, Required_Skill_Name__c,
                   Skill_Category__c, Minimum_Proficiency__c,
                   Is_Mandatory__c
            FROM Role_Skill_Requirement__c
            WHERE Job_Role__c = :role.Id
            ORDER BY Required_Skill_Name__c
        ];

        List<Skill__c> studentSkills = [
            SELECT Id, Skill_Name__c, Name,
                   Skill_Category__c, Proficiency_Score__c,
                   Evidence_Status__c
            FROM Skill__c
            WHERE Student_Profile__c = :student.Id
              AND Evidence_Status__c = 'Verified'
        ];

        Map<String, Skill__c> verifiedSkills =
            new Map<String, Skill__c>();

        for (Skill__c skill : studentSkills) {

            String skillKey = normalize(skill.Skill_Name__c);

            if (String.isBlank(skillKey)) {
                skillKey = normalize(skill.Name);
            }

            if (!String.isBlank(skillKey)) {
                verifiedSkills.put(skillKey, skill);
            }
        }

        AnalysisResponse response = new AnalysisResponse();

        response.studentName = student.Name;
        response.jobRoleName = role.Name;
        response.readinessScore =
            student.Readiness_Score__c;

        response.totalRequirements = requirements.size();
        response.matchedSkills = 0;
        response.missingSkills = 0;
        response.proficiencyGaps = 0;
        response.skillGaps = new List<SkillGapItem>();

        for (Role_Skill_Requirement__c requirement : requirements) {

            SkillGapItem item = new SkillGapItem();

            item.requiredSkillName =
                requirement.Required_Skill_Name__c;

            item.skillCategory = requirement.Skill_Category__c;

            item.requiredProficiency =
                requirement.Minimum_Proficiency__c == null
                ? 0 : requirement.Minimum_Proficiency__c;

            item.isMandatory = requirement.Is_Mandatory__c;
            item.actualProficiency = 0;
            item.skillGap = item.requiredProficiency;
            item.isVerified = false;

            String key =
                normalize(requirement.Required_Skill_Name__c);

            if (verifiedSkills.containsKey(key)) {

                Skill__c matchedSkill = verifiedSkills.get(key);

                item.actualProficiency =
                    matchedSkill.Proficiency_Score__c == null
                    ? 0 : matchedSkill.Proficiency_Score__c;

                item.skillGap = Math.max(
                    0,
                    item.requiredProficiency -
                    item.actualProficiency
                );

                item.isVerified = true;

                if (item.skillGap == 0) {
                    item.status = 'Matched';
                    response.matchedSkills++;
                } else {
                    item.status = 'Proficiency Gap';
                    response.proficiencyGaps++;
                }

            } else {
                item.status = 'Missing Skill';
                response.missingSkills++;
            }

            response.skillGaps.add(item);
        }

        response.studentId = student.Id;
        response.jobRoleId = role.Id;
        return response;
    }

    @AuraEnabled
    public static AnalysisResponse analyzeStudent(Id studentProfileId) {
        AnalysisResponse response = compare(studentProfileId);
        // A plan is already being written for this student: reuse it instead of paying for
        // a second AI call (e.g. a double click, or pressing the button again after leaving).
        List<AI_Analysis__c> running = [
            SELECT Id FROM AI_Analysis__c
            WHERE Student_Profile__c = :response.studentId
              AND Analysis_Status__c = :PlacementRecommendationService.STATUS_PENDING
              AND CreatedDate > :Datetime.now().addMinutes(-10)
            ORDER BY CreatedDate DESC LIMIT 1
        ];
        if (!running.isEmpty()) {
            response.analysisRecordId = running[0].Id;
            return response;
        }
        Student_Profile__c student = new Student_Profile__c(Id = response.studentId,
            Readiness_Score__c = response.readinessScore);
        Job_Role__c role = new Job_Role__c(Id = response.jobRoleId);
        // Prepare saved analysis details.

        List<String> strengths = new List<String>();
        List<String> gaps = new List<String>();

        for (SkillGapItem item : response.skillGaps) {

            if (item.status == 'Matched') {
                strengths.add(
                    item.requiredSkillName +
                    ' (Proficiency: ' +
                    String.valueOf(item.actualProficiency) +
                    ')'
                );
            } else {
                gaps.add(
                    item.requiredSkillName +
                    ' | Status: ' + item.status +
                    ' | Required: ' +
                    String.valueOf(item.requiredProficiency) +
                    ' | Actual: ' +
                    String.valueOf(item.actualProficiency) +
                    ' | Mandatory: ' +
                    String.valueOf(item.isMandatory)
                );
            }
        }

        // Save the analysis, then generate the AI plan in a separate
        // transaction (a callout cannot follow DML in this one).

        AI_Analysis__c savedAnalysis = new AI_Analysis__c();

        savedAnalysis.Student_Profile__c = student.Id;
        savedAnalysis.Job_Role__c = role.Id;
        savedAnalysis.Analysis_Date__c = Date.today();
        savedAnalysis.Analysis_Status__c =
            PlacementRecommendationService.STATUS_PENDING;
        savedAnalysis.AI_Provider__c = 'Pending Gemini';

        savedAnalysis.Readiness_Score_Snapshot__c =
            student.Readiness_Score__c;

        savedAnalysis.Key_Strengths__c =
            strengths.isEmpty()
            ? 'No matched skills yet.'
            : String.join(strengths, '\n');

        savedAnalysis.Identified_Skill_Gaps__c =
            gaps.isEmpty()
            ? 'No skill gaps identified.'
            : String.join(gaps, '\n');

        insert as system savedAnalysis;

        response.analysisRecordId = savedAnalysis.Id;

        System.enqueueJob(new RecommendationJob(savedAnalysis.Id));

        return response;
    }

    public class AiPlanStatus {
        @AuraEnabled public Id analysisId { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String recommendations { get; set; }
        @AuraEnabled public String roadmap { get; set; }
        @AuraEnabled public String errorDetails { get; set; }
        @AuraEnabled public Date analysisDate { get; set; }
        @AuraEnabled public String reviewStatus { get; set; }
        @AuraEnabled public String mentorComments { get; set; }
    }

    /** What the Career plan page shows when it opens: the live comparison and the latest saved plan. */
    public class CareerPlan {
        @AuraEnabled public AnalysisResponse comparison { get; set; }
        @AuraEnabled public String comparisonError { get; set; }
        @AuraEnabled public AiPlanStatus latest { get; set; }
        @AuraEnabled public Boolean hasMentor { get; set; }
    }

    /**
     * Opens the Career plan page with what the student already has, so the page and the
     * dashboard always agree and a plan is never lost when the student leaves the page.
     */
    @AuraEnabled
    public static CareerPlan getCareerPlan(Id studentProfileId) {
        Id sid = PortalController.resolveStudent(studentProfileId);
        CareerPlan cp = new CareerPlan();
        Student_Profile__c p = [SELECT Mentor__c, Target_Job_Role__c FROM Student_Profile__c WHERE Id = :sid];
        cp.hasMentor = p.Mentor__c != null;
        if (String.isBlank(p.Target_Job_Role__c) || p.Target_Job_Role__c == 'Not Decided') {
            cp.comparisonError = 'Choose your target job role first. Ask your placement coordinator to set it on your profile.';
        } else {
            try {
                cp.comparison = compare(sid);
            } catch (AuraHandledException e) {
                // AuraHandledException hides its text from getMessage(), so say it plainly here.
                cp.comparisonError = 'Your target role (' + p.Target_Job_Role__c + ') has no skill requirements set up yet.';
            }
        }
        List<AI_Analysis__c> rows = [
            SELECT Id, Analysis_Status__c, Personalised_Recommendations__c, Learning_Roadmap__c,
                   Error_Details__c, Analysis_Date__c, Mentor_Review_Status__c, Mentor_Comments__c
            FROM AI_Analysis__c
            WHERE Student_Profile__c = :sid
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (!rows.isEmpty()) {
            cp.latest = toStatus(rows[0]);
        }
        return cp;
    }

    private static AiPlanStatus toStatus(AI_Analysis__c row) {
        AiPlanStatus result = new AiPlanStatus();
        result.analysisId = row.Id;
        result.status = row.Analysis_Status__c;
        result.recommendations = row.Personalised_Recommendations__c;
        result.roadmap = row.Learning_Roadmap__c;
        result.errorDetails = row.Error_Details__c;
        result.analysisDate = row.Analysis_Date__c;
        result.reviewStatus = row.Mentor_Review_Status__c;
        result.mentorComments = row.Mentor_Comments__c;
        return result;
    }

    /** Polled by the skillGapAnalysis component until the AI plan is ready. */
    @AuraEnabled
    public static AiPlanStatus getAiPlanStatus(Id analysisId) {

        List<AI_Analysis__c> rows = [
            SELECT Id, Analysis_Status__c, Personalised_Recommendations__c,
                   Learning_Roadmap__c, Error_Details__c, Analysis_Date__c,
                   Mentor_Review_Status__c, Mentor_Comments__c
            FROM AI_Analysis__c
            WHERE Id = :analysisId
            LIMIT 1
        ];

        if (rows.isEmpty()) {
            throw new AuraHandledException('Analysis not found.');
        }

        AiPlanStatus result = toStatus(rows[0]);
        return result;
    }

    private static String normalize(String value) {
        return value == null
            ? ''
            : value.trim().toLowerCase();
    }
}
