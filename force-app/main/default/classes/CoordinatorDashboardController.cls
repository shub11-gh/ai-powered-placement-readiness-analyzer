public with sharing class CoordinatorDashboardController {

    public class DashboardData {
        @AuraEnabled public Integer totalStudents { get; set; }
        @AuraEnabled public Integer readyStudents { get; set; }        // Ready + Almost Ready
        @AuraEnabled public Integer improvementStudents { get; set; }  // Developing + At Risk
        @AuraEnabled public Integer notAssessedStudents { get; set; }
        @AuraEnabled public Decimal averageReadiness { get; set; }     // over assessed students
        @AuraEnabled public Map<String, Integer> bandCounts { get; set; }
        @AuraEnabled public List<StudentRow> students { get; set; }
        @AuraEnabled public List<String> dimensionLabels { get; set; }
        @AuraEnabled public List<HeatRow> heatmap { get; set; }
    }

    /** One branch: average score per readiness area across its assessed students. */
    public class HeatRow {
        @AuraEnabled public String branch { get; set; }
        @AuraEnabled public Integer students { get; set; }
        @AuraEnabled public List<Decimal> values { get; set; }
    }

    public class StudentRow {
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public String studentName { get; set; }
        @AuraEnabled public String usn { get; set; }
        @AuraEnabled public String branch { get; set; }
        @AuraEnabled public Decimal cgpa { get; set; }
        @AuraEnabled public String targetRole { get; set; }
        @AuraEnabled public Decimal readinessScore { get; set; }
        @AuraEnabled public String readinessStatus { get; set; }
        @AuraEnabled public Decimal coverage { get; set; }
    }

    private static final Set<String> ON_TRACK = new Set<String>{ 'Ready', 'Almost Ready' };

    /** Not cached, so the overview shows changes made since it was last opened. */
    @AuraEnabled
    public static DashboardData getDashboard() {
        return getDashboardData();
    }

    @AuraEnabled(cacheable=true)
    public static DashboardData getDashboardData() {

        DashboardData result = new DashboardData();
        result.students = new List<StudentRow>();
        result.totalStudents = 0;
        result.readyStudents = 0;
        result.improvementStudents = 0;
        result.notAssessedStudents = 0;
        result.averageReadiness = 0;
        result.bandCounts = new Map<String, Integer>{
            'Ready' => 0, 'Almost Ready' => 0, 'Developing' => 0,
            'At Risk' => 0, ReadinessScoringService.BAND_PROVISIONAL => 0,
            ReadinessScoringService.BAND_NOT_ASSESSED => 0,
            ReadinessScoringService.BAND_FOUNDATION => 0
        };

        List<Student_Profile__c> profiles = [
            SELECT Id, Name, USN__c, Branch__c, CGPA__c,
                   Target_Job_Role__c, Readiness_Score__c,
                   Readiness_Band__c, Readiness_Coverage__c
            FROM Student_Profile__c
            ORDER BY Name
            LIMIT 2000
        ];

        Decimal totalScore = 0;
        Integer scored = 0;

        for (Student_Profile__c profile : profiles) {

            StudentRow row = new StudentRow();
            row.studentId = profile.Id;
            row.studentName = profile.Name;
            row.usn = profile.USN__c;
            row.branch = profile.Branch__c;
            row.cgpa = profile.CGPA__c;
            row.targetRole = profile.Target_Job_Role__c;
            row.readinessScore = profile.Readiness_Score__c;
            row.readinessStatus = String.isBlank(profile.Readiness_Band__c)
                ? ReadinessScoringService.BAND_NOT_ASSESSED : profile.Readiness_Band__c;
            row.coverage = profile.Readiness_Coverage__c;

            result.students.add(row);
            result.totalStudents++;

            if (result.bandCounts.containsKey(row.readinessStatus)) {
                result.bandCounts.put(row.readinessStatus,
                    result.bandCounts.get(row.readinessStatus) + 1);
            }

            if (row.readinessScore == null) {
                // Foundation-track students are not assessed for placement yet, by design.
                if (row.readinessStatus != ReadinessScoringService.BAND_FOUNDATION) {
                    result.notAssessedStudents++;
                }
                continue;
            }
            totalScore += row.readinessScore;
            scored++;
            if (ON_TRACK.contains(row.readinessStatus)) {
                result.readyStudents++;
            } else if (row.readinessStatus != ReadinessScoringService.BAND_PROVISIONAL) {
                // Provisional students count in neither card until more areas are assessed.
                result.improvementStudents++;
            }
        }

        if (scored > 0) {
            result.averageReadiness = (totalScore / scored).setScale(1, RoundingMode.HALF_UP);
        }

        buildHeatmap(result, profiles);
        return result;
    }

    /** Branch x readiness-area averages, so the placement cell can see where each branch is weakest. */
    @TestVisible
    private static void buildHeatmap(DashboardData result, List<Student_Profile__c> profiles) {
        result.dimensionLabels = new List<String>();
        for (String d : ReadinessScoringService.DIMENSIONS) {
            result.dimensionLabels.add(ReadinessScoringService.DIMENSION_LABELS.get(d));
        }
        result.heatmap = new List<HeatRow>();

        Map<Id, String> branchById = new Map<Id, String>();
        for (Student_Profile__c p : profiles) {
            if (p.Readiness_Score__c != null) {
                branchById.put(p.Id, String.isBlank(p.Branch__c) ? 'Other' : p.Branch__c);
            }
        }
        if (branchById.isEmpty()) {
            return;
        }
        Map<Id, ReadinessScoringService.Result> calc = ReadinessScoringService.calculate(branchById.keySet());

        Map<String, Decimal[]> sums = new Map<String, Decimal[]>();
        Map<String, Integer[]> counts = new Map<String, Integer[]>();
        Map<String, Integer> studentsByBranch = new Map<String, Integer>();
        Integer n = ReadinessScoringService.DIMENSIONS.size();
        for (Id sid : calc.keySet()) {
            String branch = branchById.get(sid);
            if (!sums.containsKey(branch)) {
                sums.put(branch, new Decimal[n]);
                counts.put(branch, new Integer[n]);
                for (Integer i = 0; i < n; i++) {
                    sums.get(branch)[i] = 0;
                    counts.get(branch)[i] = 0;
                }
                studentsByBranch.put(branch, 0);
            }
            studentsByBranch.put(branch, studentsByBranch.get(branch) + 1);
            for (Integer i = 0; i < n; i++) {
                Decimal v = calc.get(sid).dimensions.get(ReadinessScoringService.DIMENSIONS[i]);
                if (v != null) {
                    sums.get(branch)[i] += v;
                    counts.get(branch)[i]++;
                }
            }
        }
        List<String> branches = new List<String>(sums.keySet());
        branches.sort();
        for (String branch : branches) {
            HeatRow row = new HeatRow();
            row.branch = branch;
            row.students = studentsByBranch.get(branch);
            row.values = new List<Decimal>();
            for (Integer i = 0; i < n; i++) {
                Integer c = counts.get(branch)[i];
                row.values.add(c == 0 ? null : (sums.get(branch)[i] / c).setScale(0, RoundingMode.HALF_UP));
            }
            result.heatmap.add(row);
        }
    }
}
