@IsTest
private class PortalControllerTest {

    @TestSetup
    static void setup() {
        Student_Profile__c mine = new Student_Profile__c(Name = 'Portal Mentee', USN__c = 'R23PORT01',
            Email__c = 'portal1@example.com', Profile_Status__c = 'Incomplete', CGPA__c = 8.0,
            Target_Job_Role__c = 'Software Developer', Mentor__c = UserInfo.getUserId());
        Student_Profile__c other = new Student_Profile__c(Name = 'Portal Other', USN__c = 'R23PORT02',
            Email__c = 'portal2@example.com', Profile_Status__c = 'Incomplete');
        insert new List<Student_Profile__c>{ mine, other };

        insert new Skill__c(Student_Profile__c = mine.Id, Name = 'Java', Skill_Name__c = 'Java',
            Skill_Category__c = 'Programming', Proficiency_Score__c = 70,
            Evidence_Status__c = 'Pending Verification', Evidence_Source__c = 'Self Reported');
        insert new List<Action_Item__c>{
            new Action_Item__c(Student_Profile__c = mine.Id, Name = 'Done', Status__c = 'Completed', Week__c = 1),
            new Action_Item__c(Student_Profile__c = mine.Id, Name = 'Late', Status__c = 'Pending',
                Due_Date__c = Date.today().addDays(-2), Week__c = 1),
            new Action_Item__c(Student_Profile__c = mine.Id, Name = 'Later', Status__c = 'Pending',
                Due_Date__c = Date.today().addDays(5), Week__c = 2)
        };
        Job_Role__c role = new Job_Role__c(Name = 'Software Developer', Is_Active__c = true);
        insert role;
        insert new AI_Analysis__c(Student_Profile__c = mine.Id, Job_Role__c = role.Id, Analysis_Date__c = Date.today(),
            Analysis_Status__c = 'Completed', Mentor_Review_Status__c = 'Approved',
            Personalised_Recommendations__c = 'x', Learning_Roadmap__c = 'y');
    }

    private static Id profileId(String usn) {
        return [SELECT Id FROM Student_Profile__c WHERE USN__c = :usn].Id;
    }

    @IsTest
    static void adminIsCoordinatorAndMentor() {
        PortalController.Context c = PortalController.getContext();
        Assert.isTrue(c.roles.contains(PortalController.ROLE_COORDINATOR), 'System admin counts as coordinator');
        Assert.isTrue(c.roles.contains(PortalController.ROLE_MENTOR), 'Has a mentee, so counts as mentor');
        Assert.isFalse(c.roles.contains(PortalController.ROLE_STUDENT));
        Assert.areEqual(PortalController.ROLE_COORDINATOR, c.primaryRole);
        Assert.isNotNull(c.initials);
        Assert.areEqual(1, c.menteeCount, 'One student has this user as mentor');
        Assert.areEqual(2, c.queueCount, 'The pending Java skill and the CGPA');
        Assert.areEqual(0, c.planCount, 'The only plan is already approved');
        Assert.isNotNull(c.firstName);
        PortalController.Context counts = PortalController.getCounts();
        Assert.areEqual(2, counts.queueCount);
    }

    @IsTest
    static void linkedStudentOpensOnTheStudentView() {
        update new Student_Profile__c(Id = profileId('R23PORT02'), Student_User__c = UserInfo.getUserId());
        PortalController.Context c = PortalController.getContext();
        Assert.areEqual(PortalController.ROLE_STUDENT, c.primaryRole);
        Assert.areEqual(profileId('R23PORT02'), c.studentProfileId);
    }

    @IsTest
    static void coordinatorListsEveryStudent() {
        List<PortalController.StudentRow> rows = PortalController.listStudents();
        Assert.areEqual(2, rows.size());
        for (PortalController.StudentRow r : rows) {
            Assert.isNotNull(r.band, 'Unscored students show Not Assessed');
        }
    }

    @IsTest
    static void snapshotIsShortButComplete() {
        PortalController.Snapshot s = PortalController.getStudentSnapshot(profileId('R23PORT01'));
        Assert.areEqual('Portal Mentee', s.name);
        Assert.areEqual(6, s.areas.size(), 'All six readiness areas');
        Assert.isTrue(s.topGaps.size() <= 3);
        Assert.areEqual(3, s.actionsTotal);
        Assert.areEqual(1, s.actionsDone);
        Assert.areEqual(1, s.actionsOverdue);
        Assert.areEqual(2, s.itemsToVerify, 'The Java skill and the CGPA');
        Assert.areEqual(8.0, s.cgpa);
        Assert.areEqual(PortalController.CGPA_PENDING, s.cgpaStatus);
        Assert.areEqual('Approved', s.planStatus);
        Assert.isNotNull(s.mentorName);
    }

    @IsTest
    static void snapshotWithoutPlanSaysSo() {
        PortalController.Snapshot s = PortalController.getStudentSnapshot(profileId('R23PORT02'));
        Assert.areEqual('No AI plan yet', s.planStatus);
        Assert.areEqual(0, s.actionsTotal);
    }

    @IsTest
    static void snapshotNeedsAStudent() {
        try {
            PortalController.getStudentSnapshot(null);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void otherUsersCannotSeeStudentsNotAssignedToThem() {
        Set<Id> assignees = new Set<Id>();
        for (PermissionSetAssignment psa : [
            SELECT AssigneeId FROM PermissionSetAssignment
            WHERE PermissionSet.Name = 'Placement_Student' AND Assignee.IsActive = true LIMIT 50
        ]) {
            assignees.add(psa.AssigneeId);
        }
        List<User> students = [
            SELECT Id FROM User WHERE Id IN :assignees AND Profile.PermissionsModifyAllData = false LIMIT 1
        ];
        if (students.isEmpty()) {
            return; // No student users in this org: nothing to check.
        }
        Id target = profileId('R23PORT01');
        System.runAs(students[0]) {
            Assert.isTrue(PortalController.listStudents().isEmpty(), 'A student lists nobody');
            try {
                PortalController.getStudentSnapshot(target);
                Assert.fail('Expected an AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }
        }
    }

    @IsTest
    static void initialsHandleMissingNames() {
        Assert.areEqual('KH', PortalController.initialsOf('Kavya', 'Hegde'));
        Assert.areEqual('H', PortalController.initialsOf(null, 'hegde'));
        Assert.areEqual('?', PortalController.initialsOf('', ''));
    }
}
