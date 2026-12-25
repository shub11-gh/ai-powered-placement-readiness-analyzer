@IsTest
private class AlertsAndInsightsTest {

    @TestSetup
    static void setup() {
        Student_Profile__c a = new Student_Profile__c(Name = 'Alpha', USN__c = 'R23ALRT01', Email__c = 'a@example.com',
            Profile_Status__c = 'Incomplete', Branch__c = 'Computer Science and Engineering',
            Target_Job_Role__c = 'Software Developer', Student_User__c = UserInfo.getUserId(), Mentor__c = UserInfo.getUserId());
        Student_Profile__c b = new Student_Profile__c(Name = 'Beta', USN__c = 'R23ALRT02', Email__c = 'b@example.com',
            Profile_Status__c = 'Incomplete', Branch__c = 'Mechanical Engineering', Target_Job_Role__c = 'Data Analyst');
        insert new List<Student_Profile__c>{ a, b };

        Assessment__c apt = new Assessment__c(Name = 'Aptitude', Assessment_Category__c = 'Aptitude',
            Maximum_Marks__c = 10, Is_Active__c = true);
        Assessment__c sql = new Assessment__c(Name = 'SQL', Assessment_Category__c = 'DBMS and SQL',
            Maximum_Marks__c = 10, Is_Active__c = true);
        insert new List<Assessment__c>{ apt, sql };
        insert new List<Assessment_Result__c>{
            new Assessment_Result__c(Student_Profile__c = a.Id, Assessment__c = apt.Id, Marks_Obtained__c = 2, Attempt_Date__c = Date.today()),
            new Assessment_Result__c(Student_Profile__c = b.Id, Assessment__c = sql.Id, Marks_Obtained__c = 8, Attempt_Date__c = Date.today())
        };
        insert new Action_Item__c(Student_Profile__c = a.Id, Name = 'Late task', Status__c = 'Pending',
            Due_Date__c = Date.today().addDays(-2), Week__c = 1);
    }

    @IsTest
    static void atRiskStudentAndMentorAreEmailed() {
        Student_Profile__c a = [SELECT Id, Readiness_Band__c FROM Student_Profile__c WHERE USN__c = 'R23ALRT01'];
        Assert.areEqual('At Risk', a.Readiness_Band__c, 'Aptitude 20% only');
        List<Messaging.SingleEmailMessage> emails = ReadinessAlerts.buildAtRiskEmails(new Set<Id>{ a.Id });
        Assert.areEqual(2, emails.size(), 'Student and mentor');
        Assert.isTrue(emails[1].getSubject().contains('Alpha'));
    }

    @IsTest
    static void overdueDigestGoesToStudentAndMentor() {
        List<Messaging.SingleEmailMessage> emails = ReadinessAlerts.buildOverdueEmails();
        Assert.areEqual(2, emails.size());
        Assert.isTrue(emails[0].getPlainTextBody().contains('Late task'));
    }

    @IsTest
    static void digestRunsOnASchedule() {
        Test.startTest();
        String jobId = System.schedule('Overdue digest test', '0 0 8 * * ?', new OverdueActionDigest());
        Test.stopTest();
        Assert.isNotNull(jobId);
    }

    @IsTest
    static void heatmapAveragesEachAreaByBranch() {
        CoordinatorDashboardController.DashboardData d = CoordinatorDashboardController.getDashboardData();
        Assert.areEqual(6, d.dimensionLabels.size());
        Assert.areEqual(2, d.heatmap.size());
        CoordinatorDashboardController.HeatRow cse = d.heatmap[0];
        Assert.areEqual('Computer Science and Engineering', cse.branch);
        Assert.areEqual(20, cse.values[2], 'Aptitude 20%');
        Assert.isNull(cse.values[1], 'SQL not assessed in this branch');
        Assert.areEqual(80, d.heatmap[1].values[1], 'Mechanical: SQL 80%');
    }

    @IsTest
    static void mutedAlertsSendNothing() {
        ReadinessAlerts.muted = true;
        Test.startTest();
        ReadinessAlerts.notifyAtRisk(new Map<Id, Student_Profile__c>([SELECT Id FROM Student_Profile__c]).keySet());
        Integer sent = Limits.getEmailInvocations();
        Test.stopTest();
        Assert.areEqual(0, sent, 'No email while alerts are muted');
    }
}
