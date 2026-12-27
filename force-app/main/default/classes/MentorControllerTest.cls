@IsTest
private class MentorControllerTest {

    @TestSetup
    static void setup() {
        Student_Profile__c s = new Student_Profile__c(Name = 'Mentee One', USN__c = 'R23MENT01',
            Email__c = 'mentee@example.com', Profile_Status__c = 'Incomplete', CGPA__c = 7.5,
            Target_Job_Role__c = 'Software Developer', Mentor__c = UserInfo.getUserId());
        Student_Profile__c other = new Student_Profile__c(Name = 'Not Mine', USN__c = 'R23MENT02',
            Email__c = 'other@example.com', Profile_Status__c = 'Incomplete');
        insert new List<Student_Profile__c>{ s, other };

        insert new Skill__c(Student_Profile__c = s.Id, Name = 'Java', Skill_Name__c = 'Java',
            Skill_Category__c = 'Programming', Proficiency_Score__c = 60,
            Evidence_Status__c = 'Pending Verification', Evidence_Source__c = 'Self Reported');
        insert new Student_Achievement__c(Student_Profile__c = s.Id, Name = 'Portfolio', Title__c = 'Portfolio',
            Achievement_Type__c = 'Project', Verification_Status__c = 'Pending Verification');
        insert new Action_Item__c(Student_Profile__c = s.Id, Name = 'Old task', Status__c = 'Pending',
            Due_Date__c = Date.today().addDays(-3), Week__c = 1);

        Job_Role__c role = new Job_Role__c(Name = 'Software Developer', Is_Active__c = true);
        insert role;
        insert new AI_Analysis__c(Student_Profile__c = s.Id, Job_Role__c = role.Id, Analysis_Date__c = Date.today(),
            Analysis_Status__c = 'Completed', Mentor_Review_Status__c = 'Pending Review',
            Personalised_Recommendations__c = '1. SQL [High priority]', Learning_Roadmap__c = 'Week 1: Joins');
    }

    private static Id mentee() {
        return [SELECT Id FROM Student_Profile__c WHERE USN__c = 'R23MENT01'].Id;
    }

    @IsTest
    static void overviewShowsMenteesQueueAndPlans() {
        MentorController.Overview o = MentorController.getOverview();
        Assert.areEqual(1, o.mentees.size(), 'Only students assigned to this mentor');
        Assert.areEqual('Mentee One', o.mentees[0].name);
        Assert.areEqual(1, o.mentees[0].overdueActions);
        Assert.areEqual(3, o.mentees[0].pendingItems, 'Skill, achievement and CGPA');
        Assert.areEqual(3, o.queue.size());
        Assert.areEqual(1, o.plans.size());
    }

    @IsTest
    static void verifyingASkillCountsItInTheScore() {
        Decimal before = [SELECT Readiness_Score__c FROM Student_Profile__c WHERE Id = :mentee()].Readiness_Score__c;
        Skill__c sk = [SELECT Id FROM Skill__c WHERE Skill_Name__c = 'Java'];

        Test.startTest();
        MentorController.Overview o = MentorController.verifySkill(sk.Id, true, 85, 'Checked GitHub');
        Test.stopTest();

        Skill__c after = [SELECT Evidence_Status__c, Proficiency_Score__c, Last_Verified_Date__c FROM Skill__c WHERE Id = :sk.Id];
        Assert.areEqual('Verified', after.Evidence_Status__c);
        Assert.areEqual(85, after.Proficiency_Score__c);
        Assert.areEqual(Date.today(), after.Last_Verified_Date__c);
        Assert.areEqual(2, o.queue.size(), 'Skill left the queue');
        Decimal score = [SELECT Readiness_Score__c FROM Student_Profile__c WHERE Id = :mentee()].Readiness_Score__c;
        Assert.areNotEqual(before, score, 'Verified skill changes the readiness score');
    }

    @IsTest
    static void rejectingAnAchievementAndValidatingProficiency() {
        Student_Achievement__c a = [SELECT Id FROM Student_Achievement__c LIMIT 1];
        try {
            MentorController.verifyAchievement(a.Id, false, ' ');
            Assert.fail('A refusal needs a reason');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
        MentorController.verifyAchievement(a.Id, false, 'The link does not open.');
        a = [SELECT Verification_Status__c, Verification_Notes__c FROM Student_Achievement__c WHERE Id = :a.Id];
        Assert.areEqual('Rejected', a.Verification_Status__c);
        Assert.areEqual('The link does not open.', a.Verification_Notes__c);

        Skill__c sk = [SELECT Id FROM Skill__c LIMIT 1];
        try {
            MentorController.verifySkill(sk.Id, true, 150, null);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void mentorChecksTheCgpa() {
        Id sid = mentee();
        try {
            MentorController.verifyCgpa(sid, true, 9.9, null);
            Assert.fail('Only the CGPA the mentor was shown can be confirmed');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
        Decimal withCgpa = profileScore(sid);

        MentorController.Overview o = MentorController.verifyCgpa(sid, true, 7.5, null);
        Assert.areEqual(2, o.queue.size(), 'The CGPA left the queue');
        Assert.areEqual('Verified', [SELECT CGPA_Status__c FROM Student_Profile__c WHERE Id = :sid].CGPA_Status__c);
        Assert.areEqual(withCgpa, profileScore(sid), 'Confirming does not change the score');

        MentorController.verifyCgpa(sid, false, 7.5, 'Your grade card shows 7.1.');
        Student_Profile__c p = [SELECT CGPA_Status__c, CGPA_Notes__c FROM Student_Profile__c WHERE Id = :sid];
        Assert.areEqual('Rejected', p.CGPA_Status__c);
        Assert.areEqual('Your grade card shows 7.1.', p.CGPA_Notes__c);
        Assert.isTrue(profileScore(sid) < withCgpa, 'A CGPA that was not accepted does not count');
    }

    private static Decimal profileScore(Id sid) {
        return ReadinessScoringService.calculate(new Set<Id>{ sid }).get(sid).dimensions.get('profile');
    }

    @IsTest
    static void planReviewNeedsACommentToRequestChanges() {
        AI_Analysis__c ai = [SELECT Id FROM AI_Analysis__c LIMIT 1];
        try {
            MentorController.reviewPlan(ai.Id, false, '');
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
        MentorController.reviewPlan(ai.Id, false, 'Add a weekly SQL mock test.');
        AI_Analysis__c reviewed = [SELECT Mentor_Review_Status__c, Mentor_Comments__c, Reviewed_By__c, Reviewed_On__c
                                   FROM AI_Analysis__c WHERE Id = :ai.Id];
        Assert.areEqual('Changes Requested', reviewed.Mentor_Review_Status__c);
        Assert.areEqual(UserInfo.getUserId(), reviewed.Reviewed_By__c);
        Assert.isNotNull(reviewed.Reviewed_On__c);

        MentorController.Overview o = MentorController.reviewPlan(ai.Id, true, null);
        Assert.areEqual('Approved', [SELECT Mentor_Review_Status__c FROM AI_Analysis__c WHERE Id = :ai.Id].Mentor_Review_Status__c);
        Assert.areEqual(0, o.plans.size());
    }

    @IsTest
    static void mentorCannotActOnOtherStudents() {
        Student_Profile__c other = [SELECT Id FROM Student_Profile__c WHERE USN__c = 'R23MENT02'];
        Skill__c sk = new Skill__c(Student_Profile__c = other.Id, Name = 'C', Skill_Name__c = 'C',
            Skill_Category__c = 'Programming', Evidence_Status__c = 'Pending Verification');
        insert sk;
        try {
            MentorController.verifySkill(sk.Id, true, null, null);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void assignedMentorGetsEditSharingAndLosesItWhenChanged() {
        // A second user who can read student profiles (sharing needs object access).
        List<User> others = new List<User>();
        for (PermissionSetAssignment psa : [
            SELECT AssigneeId FROM PermissionSetAssignment
            WHERE PermissionSet.Name IN ('Placement_Student', 'Placement_Mentor')
              AND Assignee.IsActive = true AND AssigneeId != :UserInfo.getUserId() LIMIT 1
        ]) {
            others.add(new User(Id = psa.AssigneeId));
        }
        if (others.isEmpty()) {
            return; // no second user in this org to share with
        }
        Id profileId = [SELECT Id FROM Student_Profile__c WHERE USN__c = 'R23MENT02'].Id;

        update new Student_Profile__c(Id = profileId, Mentor__c = others[0].Id);
        List<Student_Profile__Share> shares = [SELECT AccessLevel FROM Student_Profile__Share
            WHERE ParentId = :profileId AND UserOrGroupId = :others[0].Id AND RowCause = 'Manual'];
        Assert.areEqual(1, shares.size());
        Assert.areEqual('Edit', shares[0].AccessLevel);

        update new Student_Profile__c(Id = profileId, Mentor__c = null);
        Assert.areEqual(0, [SELECT COUNT() FROM Student_Profile__Share
            WHERE ParentId = :profileId AND UserOrGroupId = :others[0].Id AND RowCause = 'Manual']);
    }
}
