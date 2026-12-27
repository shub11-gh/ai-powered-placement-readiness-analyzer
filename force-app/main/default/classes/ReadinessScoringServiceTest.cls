@IsTest
private class ReadinessScoringServiceTest {

    // Expected numbers were cross-checked against the Python engine
    // (placeready/app/scoring.py role_result) for the same inputs.

    @TestSetup
    static void setup() {
        Student_Profile__c s = new Student_Profile__c(
            Name = 'Test Student',
            USN__c = 'R23TEST001',
            Email__c = 'test.student@example.com',
            CGPA__c = 8,
            GitHub_URL__c = 'https://github.com/example',
            Target_Job_Role__c = 'Software Developer',
            Profile_Status__c = 'Incomplete'
        );
        insert s;

        Assessment__c coding = new Assessment__c(Name = 'Java Basics', Assessment_Category__c = 'Programming',
            Maximum_Marks__c = 10, Is_Active__c = true);
        Assessment__c sql = new Assessment__c(Name = 'SQL Basics', Assessment_Category__c = 'DBMS and SQL',
            Maximum_Marks__c = 20, Is_Active__c = true);
        insert new List<Assessment__c>{ coding, sql };

        // Older, weaker attempt of the coding test: must be ignored in favour of the latest.
        insert new Assessment_Result__c(Student_Profile__c = s.Id, Assessment__c = coding.Id,
            Marks_Obtained__c = 2, Attempt_Date__c = Date.today().addDays(-10));
        insert new List<Assessment_Result__c>{
            new Assessment_Result__c(Student_Profile__c = s.Id, Assessment__c = coding.Id,
                Marks_Obtained__c = 8, Attempt_Date__c = Date.today()),          // 80%
            new Assessment_Result__c(Student_Profile__c = s.Id, Assessment__c = sql.Id,
                Marks_Obtained__c = 10, Attempt_Date__c = Date.today())          // 50%
        };

        insert new Skill__c(Student_Profile__c = s.Id, Name = 'Java', Skill_Name__c = 'Java',
            Skill_Category__c = 'Programming', Proficiency_Score__c = 90,
            Evidence_Status__c = 'Verified', Last_Verified_Date__c = Date.today());

        insert new Student_Achievement__c(Student_Profile__c = s.Id, Name = 'Portfolio site', Title__c = 'Portfolio site',
            Achievement_Type__c = 'Project', Verification_Status__c = 'Verified');
    }

    private static Student_Profile__c student() {
        return [SELECT Id, Readiness_Score__c, Readiness_Band__c, Readiness_Coverage__c, Readiness_Role__c,
                       Last_Readiness_Assessment__c
                FROM Student_Profile__c WHERE USN__c = 'R23TEST001'];
    }

    @IsTest
    static void triggersScoreTheStudentFromAllEvidence() {
        Student_Profile__c s = student();

        // coding = 0.7*80 + 0.3*90 = 83; sql = 50; profile = 24 + 6.7 + 5 = 35.7
        // Software Developer: (0.30*83 + 0.10*50 + 0.20*35.7) / 0.60 = 61.7, coverage 60%
        Assert.areEqual(61.7, s.Readiness_Score__c);
        Assert.areEqual('Developing', s.Readiness_Band__c);
        Assert.areEqual(60, s.Readiness_Coverage__c);
        Assert.areEqual('Software Developer', s.Readiness_Role__c);
        Assert.isNotNull(s.Last_Readiness_Assessment__c);

        Readiness_Assessment__c latest = [
            SELECT Readiness_Score__c, Coding_Score__c, SQL_Score__c, Profile_Score__c, Aptitude_Score__c,
                   Scoring_Version__c, Explanation__c
            FROM Readiness_Assessment__c WHERE Student_Profile__c = :s.Id
            ORDER BY Assessed_On__c DESC, CreatedDate DESC, Name DESC LIMIT 1
        ];
        Assert.areEqual(61.7, latest.Readiness_Score__c);
        Assert.areEqual(83.0, latest.Coding_Score__c);
        Assert.areEqual(50.0, latest.SQL_Score__c);
        Assert.areEqual(35.7, latest.Profile_Score__c);
        Assert.isNull(latest.Aptitude_Score__c, 'Not assessed must stay blank, not zero');
        Assert.areEqual(ReadinessScoringService.SCORING_VERSION, latest.Scoring_Version__c);
        Assert.isTrue(latest.Explanation__c.contains('"gaps"'));
    }

    @IsTest
    static void gapsAreRankedByWeightTimesShortfall() {
        Id studentId = student().Id;
        ReadinessScoringService.Result r = ReadinessScoringService.calculate(new Set<Id>{ studentId }).get(studentId);

        // Unassessed Core CS (0.15 x 70 = 10.5) outranks unassessed Aptitude (0.15 x 60 = 9).
        Assert.areEqual('corecs', r.gaps[0].dimension);
        Assert.isNull(r.gaps[0].score);
        Assert.areEqual('aptitude', r.gaps[1].dimension);
        for (ReadinessScoringService.Gap g : r.gaps) {
            Assert.areNotEqual('coding', g.dimension, 'Coding 83 meets the 75 benchmark');
        }
    }

    @IsTest
    static void unchangedRecalculationAddsNoSnapshot() {
        Id studentId = student().Id;
        Integer before = [SELECT COUNT() FROM Readiness_Assessment__c WHERE Student_Profile__c = :studentId];
        Test.startTest();
        ReadinessScoringService.recalculate(new Set<Id>{ studentId });
        Test.stopTest();
        Integer afterCount = [SELECT COUNT() FROM Readiness_Assessment__c WHERE Student_Profile__c = :studentId];
        Assert.areEqual(before, afterCount);
    }

    @IsTest
    static void profileChangeRescores() {
        Student_Profile__c s = student();
        Test.startTest();
        update new Student_Profile__c(Id = s.Id, CGPA__c = 10);
        Test.stopTest();
        // profile = 30 + 6.7 + 5 = 41.7 -> (24.9 + 5 + 8.34) / 0.6 = 63.7
        Assert.areEqual(63.7, student().Readiness_Score__c);
    }

    @IsTest
    static void deletingEvidenceRescores() {
        Student_Profile__c s = student();
        Test.startTest();
        delete [SELECT Id FROM Assessment_Result__c WHERE Assessment__r.Assessment_Category__c = 'DBMS and SQL'];
        Test.stopTest();
        // Without SQL: (24.9 + 7.14) / 0.5 = 64.1, coverage 50%
        Student_Profile__c after = student();
        Assert.areEqual(64.1, after.Readiness_Score__c);
        Assert.areEqual(50, after.Readiness_Coverage__c);
    }

    @IsTest
    static void noEvidenceMeansNotAssessed() {
        Student_Profile__c empty = new Student_Profile__c(Name = 'Empty', USN__c = 'R23TEST002',
            Email__c = 'empty@example.com', Target_Job_Role__c = 'Data Analyst',
            Profile_Status__c = 'Incomplete');
        insert empty;
        Student_Profile__c s = [SELECT Readiness_Score__c, Readiness_Band__c FROM Student_Profile__c WHERE Id = :empty.Id];
        Assert.isNull(s.Readiness_Score__c);
        Assert.areEqual(ReadinessScoringService.BAND_NOT_ASSESSED, s.Readiness_Band__c);
        Assert.areEqual(0, [SELECT COUNT() FROM Readiness_Assessment__c WHERE Student_Profile__c = :empty.Id]);
    }

    @IsTest
    static void bestFitRoleIsUsedWhenNoTargetChosen() {
        ReadinessScoringService.Result r = new ReadinessScoringService.Result();
        r.dimensions = new Map<String, Decimal>{
            'coding' => 83, 'sql' => 50, 'aptitude' => 70, 'corecs' => 72,
            'communication' => 65, 'profile' => 35.7
        };
        ReadinessScoringService.scoreAgainstRoles(r, 'Not Decided');
        // Python fit: software_developer 92.1 is the highest of the five roles.
        Assert.areEqual('Software Developer', r.role);
        Assert.areEqual('best-fit', r.roleSource);
        Assert.areEqual(5, r.roles.size());
        Assert.areEqual(100, r.coverage);
    }

    @IsTest
    static void bandsComeFromCustomMetadata() {
        Assert.areEqual('Ready', ReadinessScoringService.bandFor(85));
        Assert.areEqual('Almost Ready', ReadinessScoringService.bandFor(65));
        Assert.areEqual('Developing', ReadinessScoringService.bandFor(50));
        Assert.areEqual('At Risk', ReadinessScoringService.bandFor(10));
        Assert.areEqual(ReadinessScoringService.BAND_NOT_ASSESSED, ReadinessScoringService.bandFor(null));
    }

    @IsTest
    static void goodScoreOnThinEvidenceIsProvisional() {
        Assert.areEqual('Provisional', ReadinessScoringService.bandFor(90, 49));
        Assert.areEqual('Provisional', ReadinessScoringService.bandFor(70, 30));
        Assert.areEqual('Ready', ReadinessScoringService.bandFor(90, 50), '50% is enough');
        Assert.areEqual('Developing', ReadinessScoringService.bandFor(50, 20));
        Assert.areEqual('At Risk', ReadinessScoringService.bandFor(20, 15), 'Low scores are still flagged');
        Assert.areEqual(ReadinessScoringService.BAND_NOT_ASSESSED, ReadinessScoringService.bandFor(null, 0));
    }

    @IsTest
    static void oneStrongTestDoesNotMakeAStudentReady() {
        Student_Profile__c s = new Student_Profile__c(Name = 'One Test', USN__c = 'R23TEST003',
            Email__c = 'one.test@example.com', Target_Job_Role__c = 'Software Developer',
            Profile_Status__c = 'Incomplete');
        insert s;
        Id codingTest = [SELECT Id FROM Assessment__c WHERE Name = 'Java Basics' LIMIT 1].Id;

        Test.startTest();
        insert new Assessment_Result__c(Student_Profile__c = s.Id, Assessment__c = codingTest,
            Marks_Obtained__c = 10, Attempt_Date__c = Date.today());
        Test.stopTest();

        s = [SELECT Readiness_Score__c, Readiness_Band__c, Readiness_Coverage__c
             FROM Student_Profile__c WHERE Id = :s.Id];
        Assert.areEqual(100, s.Readiness_Score__c);
        Assert.areEqual(30, s.Readiness_Coverage__c);
        Assert.areEqual(ReadinessScoringService.BAND_PROVISIONAL, s.Readiness_Band__c);
    }

    @IsTest
    static void allFiveRolesAreConfigured() {
        Map<String, ReadinessScoringService.RoleProfile> roles = ReadinessScoringService.getRoles();
        Assert.areEqual(5, roles.size());
        for (ReadinessScoringService.RoleProfile p : roles.values()) {
            Decimal total = 0;
            for (Decimal w : p.weights.values()) {
                total += w;
            }
            Assert.areEqual(1.00, total.setScale(2), p.name + ' weights must sum to 1');
        }
    }
}
