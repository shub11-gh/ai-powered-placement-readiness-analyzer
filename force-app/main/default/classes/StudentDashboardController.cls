public with sharing class StudentDashboardController {

    public class DimensionRow {
        @AuraEnabled public String code { get; set; }
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public Decimal score { get; set; }
        @AuraEnabled public Decimal required { get; set; }
        @AuraEnabled public Boolean assessed { get; set; }
        @AuraEnabled public Boolean meetsBenchmark { get; set; }
    }

    public class GapRow {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String note { get; set; }
        @AuraEnabled public Decimal severity { get; set; }
    }

    public class TrendPoint {
        @AuraEnabled public Datetime assessedOn { get; set; }
        @AuraEnabled public Decimal score { get; set; }
        @AuraEnabled public String band { get; set; }
    }

    public class DashboardData {
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public String studentName { get; set; }
        @AuraEnabled public String usn { get; set; }
        @AuraEnabled public String branch { get; set; }
        @AuraEnabled public Decimal cgpa { get; set; }
        @AuraEnabled public Integer graduationYear { get; set; }
        @AuraEnabled public String targetRole { get; set; }
        @AuraEnabled public Decimal readinessScore { get; set; }
        @AuraEnabled public String readinessStatus { get; set; }
        @AuraEnabled public String readinessRole { get; set; }
        @AuraEnabled public String readinessRoleSource { get; set; }
        @AuraEnabled public Decimal readinessCoverage { get; set; }
        @AuraEnabled public Integer assessmentCount { get; set; }
        @AuraEnabled public Decimal assessmentAverage { get; set; }
        @AuraEnabled public Integer verifiedSkillCount { get; set; }
        @AuraEnabled public List<DimensionRow> dimensions { get; set; }
        @AuraEnabled public List<GapRow> gaps { get; set; }
        @AuraEnabled public List<TrendPoint> trend { get; set; }
        @AuraEnabled public String aiRecommendations { get; set; }
        @AuraEnabled public String learningRoadmap { get; set; }
        @AuraEnabled public String aiStatus { get; set; }
        @AuraEnabled public Date analysisDate { get; set; }
        @AuraEnabled public String mentorName { get; set; }
        @AuraEnabled public String planReviewStatus { get; set; }
        @AuraEnabled public String mentorComments { get; set; }
    }

    /**
     * Not cached: the portal opens the dashboard again after every test, task or plan, and
     * must show the new numbers straight away.
     */
    @AuraEnabled
    public static DashboardData getDashboard() {
        return getDashboardData();
    }

    @AuraEnabled(cacheable=true)
    public static DashboardData getDashboardData() {

        List<Student_Profile__c> students = [
            SELECT Id, Name, USN__c, Branch__c,
                   CGPA__c, Graduation_Year__c,
                   Target_Job_Role__c,
                   Readiness_Score__c, Readiness_Band__c,
                   Readiness_Role__c, Readiness_Coverage__c,
                   Assessment_Count__c,
                   Verified_Skill_Count__c, Mentor__c
            FROM Student_Profile__c
            WHERE Student_User__c = :UserInfo.getUserId()
            LIMIT 1
        ];

        if (students.isEmpty()) {
            throw new AuraHandledException(
                'No student profile is linked to your Salesforce user.'
            );
        }

        Student_Profile__c student = students[0];

        DashboardData data = new DashboardData();

        data.studentId = student.Id;
        data.studentName = student.Name;
        data.usn = student.USN__c;
        data.branch = student.Branch__c;
        data.cgpa = student.CGPA__c;

        data.graduationYear =
            student.Graduation_Year__c == null
            ? null : student.Graduation_Year__c.intValue();

        data.targetRole = student.Target_Job_Role__c;
        data.mentorName = PersonNames.of(student.Mentor__c);
        data.readinessScore = student.Readiness_Score__c;
        data.readinessStatus = String.isBlank(student.Readiness_Band__c)
            ? ReadinessScoringService.BAND_NOT_ASSESSED : student.Readiness_Band__c;
        data.readinessRole = student.Readiness_Role__c;
        data.readinessCoverage = student.Readiness_Coverage__c;

        data.assessmentCount =
            student.Assessment_Count__c == null
            ? 0 : student.Assessment_Count__c.intValue();

        // Average of each test's latest attempt, the same attempts the readiness score uses,
        // so a retaken test is not counted twice.
        Decimal total = 0;
        Integer counted = 0;
        Set<Id> seenTests = new Set<Id>();
        for (Assessment_Result__c r : [
            SELECT Assessment__c, Assessment_Percentage__c FROM Assessment_Result__c
            WHERE Student_Profile__c = :student.Id
            ORDER BY Attempt_Date__c DESC NULLS LAST, CreatedDate DESC
        ]) {
            if (r.Assessment__c != null && !seenTests.add(r.Assessment__c)) {
                continue;
            }
            if (r.Assessment_Percentage__c != null) {
                total += r.Assessment_Percentage__c;
                counted++;
            }
        }
        data.assessmentAverage = counted == 0
            ? 0.0 : (total / counted).setScale(1, RoundingMode.HALF_UP);

        data.verifiedSkillCount =
            student.Verified_Skill_Count__c == null
            ? 0 : student.Verified_Skill_Count__c.intValue();

        addBreakdown(data, student.Id);
        addTrend(data, student.Id);

        // Fetch the latest successfully completed AI analysis.
        List<AI_Analysis__c> analyses = [
            SELECT Personalised_Recommendations__c,
                   Learning_Roadmap__c,
                   Analysis_Status__c,
                   Analysis_Date__c,
                   Mentor_Review_Status__c, Mentor_Comments__c
            FROM AI_Analysis__c
            WHERE Student_Profile__c = :student.Id
            AND Analysis_Status__c = 'Completed'
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        if (!analyses.isEmpty()) {
            data.aiRecommendations = analyses[0].Personalised_Recommendations__c;
            data.learningRoadmap = analyses[0].Learning_Roadmap__c;
            data.aiStatus = analyses[0].Analysis_Status__c;
            data.analysisDate = analyses[0].Analysis_Date__c;
            data.planReviewStatus = analyses[0].Mentor_Review_Status__c;
            data.mentorComments = analyses[0].Mentor_Comments__c;
        }

        return data;
    }

    /** Six dimension scores against the role benchmark, plus the top four gaps. */
    @TestVisible
    private static void addBreakdown(DashboardData data, Id studentId) {
        data.dimensions = new List<DimensionRow>();
        data.gaps = new List<GapRow>();

        ReadinessScoringService.Result r =
            ReadinessScoringService.calculate(new Set<Id>{ studentId }).get(studentId);
        if (r == null) {
            return;
        }
        data.readinessRoleSource = r.roleSource;

        ReadinessScoringService.RoleProfile role =
            r.role == null ? null : ReadinessScoringService.getRoles().get(r.role);

        for (String dim : ReadinessScoringService.DIMENSIONS) {
            DimensionRow row = new DimensionRow();
            row.code = dim;
            row.label = ReadinessScoringService.DIMENSION_LABELS.get(dim);
            row.score = r.dimensions.get(dim);
            row.required = role == null ? null : role.required.get(dim);
            row.assessed = row.score != null;
            row.meetsBenchmark = row.assessed && row.required != null && row.score >= row.required;
            data.dimensions.add(row);
        }

        for (ReadinessScoringService.Gap g : r.gaps) {
            if (data.gaps.size() == 4) {
                break;
            }
            GapRow row = new GapRow();
            row.label = g.label;
            row.note = g.note;
            row.severity = g.severity;
            data.gaps.add(row);
        }
    }

    /** Last 10 readiness snapshots, oldest first. */
    private static void addTrend(DashboardData data, Id studentId) {
        data.trend = new List<TrendPoint>();
        List<Readiness_Assessment__c> rows = [
            SELECT Assessed_On__c, Readiness_Score__c, Readiness_Band__c
            FROM Readiness_Assessment__c
            WHERE Student_Profile__c = :studentId
            ORDER BY Assessed_On__c DESC, Name DESC
            LIMIT 10
        ];
        for (Integer i = rows.size() - 1; i >= 0; i--) {
            TrendPoint p = new TrendPoint();
            p.assessedOn = rows[i].Assessed_On__c;
            p.score = rows[i].Readiness_Score__c;
            p.band = rows[i].Readiness_Band__c;
            data.trend.add(p);
        }
    }
}
