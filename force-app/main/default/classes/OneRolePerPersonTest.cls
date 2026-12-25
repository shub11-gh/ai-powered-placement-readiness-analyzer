/**
 * One person, one role: a mentor or coordinator login can never be linked to a student
 * profile, and a student's mentor must be a mentor login.
 */
@IsTest
private class OneRolePerPersonTest {

    private static User newUser(String alias, String permissionSet) {
        Profile standard = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = alias, Email = alias + '@example.com', EmailEncodingKey = 'UTF-8',
            LastName = alias, LanguageLocaleKey = 'en_US', LocaleSidKey = 'en_US',
            ProfileId = standard.Id, TimeZoneSidKey = 'Asia/Kolkata',
            UserName = alias + Datetime.now().getTime() + '@example.com'
        );
        // User and permission set rows must be saved apart from other records (mixed DML).
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert u;
            insert new PermissionSetAssignment(AssigneeId = u.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = :permissionSet].Id);
        }
        return u;
    }

    private static Student_Profile__c profile() {
        Student_Profile__c p = new Student_Profile__c(Name = 'Role Test', USN__c = 'R23ROLE01',
            Email__c = 'role@example.com', Profile_Status__c = 'Incomplete', Target_Job_Role__c = 'Not Decided');
        insert p;
        return p;
    }

    private static void expectError(Student_Profile__c p, String text) {
        try {
            update p;
            Assert.fail('Expected the update to be refused');
        } catch (DmlException e) {
            Assert.isTrue(e.getMessage().contains(text), e.getMessage());
        }
    }

    @IsTest
    static void staffLoginsCannotBeStudents() {
        User mentor = newUser('rmnt', 'Placement_Mentor');
        User coordinator = newUser('rcoo', 'Placement_Coordinator');
        Student_Profile__c p = profile();
        ReadinessTriggerHandler.enforceRoles = true;

        expectError(new Student_Profile__c(Id = p.Id, Student_User__c = mentor.Id), 'mentor or coordinator');
        expectError(new Student_Profile__c(Id = p.Id, Student_User__c = coordinator.Id), 'mentor or coordinator');
    }

    @IsTest
    static void mentorMustBeAMentorLogin() {
        User mentor = newUser('rmnt2', 'Placement_Mentor');
        User coordinator = newUser('rcoo2', 'Placement_Coordinator');
        User student = newUser('rstu', 'Placement_Student');
        Student_Profile__c p = profile();
        ReadinessTriggerHandler.enforceRoles = true;

        expectError(new Student_Profile__c(Id = p.Id, Mentor__c = coordinator.Id), 'Choose a mentor login');
        expectError(new Student_Profile__c(Id = p.Id, Student_User__c = student.Id, Mentor__c = student.Id),
            'own mentor');

        update new Student_Profile__c(Id = p.Id, Student_User__c = student.Id, Mentor__c = mentor.Id);
        Student_Profile__c saved = [SELECT Student_User__c, Mentor__c FROM Student_Profile__c WHERE Id = :p.Id];
        Assert.areEqual(student.Id, saved.Student_User__c);
        Assert.areEqual(mentor.Id, saved.Mentor__c);
    }
}
