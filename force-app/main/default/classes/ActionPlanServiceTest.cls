@IsTest
private class ActionPlanServiceTest {

    // Student: Programming test 50%, CGPA 7, target Software Developer.
    // Gaps by severity: Core CS (unassessed) > Aptitude (unassessed) > Coding 50/75 >
    // Profile 21/55 > Communication (unassessed) > SQL (unassessed).

    @TestSetup
    static void setup() {
        Student_Profile__c s = new Student_Profile__c(
            Name = 'Plan Student', USN__c = 'R23PLAN001', Email__c = 'plan@example.com',
            Profile_Status__c = 'Incomplete', CGPA__c = 7,
            Target_Job_Role__c = 'Software Developer', Student_User__c = UserInfo.getUserId()
        );
        insert s;

        Assessment__c a = new Assessment__c(Name = 'Java Basics', Assessment_Category__c = 'Programming',
            Maximum_Marks__c = 10, Is_Active__c = true);
        insert a;
        insert new Assessment_Result__c(Student_Profile__c = s.Id, Assessment__c = a.Id,
            Marks_Obtained__c = 5, Attempt_Date__c = Date.today());

        insert new List<Learning_Resource__c>{
            res('cs-1', 'corecs', 1), res('cs-2', 'corecs', 2),
            res('apt-1', 'aptitude', 1),
            res('cod-1', 'coding', 1), res('cod-2', 'coding', 2),
            res('pro-1', 'profile', 1),
            res('com-1', 'communication', 1),
            res('sql-1', 'sql', 1), res('sql-3', 'sql', 3),
            new Learning_Resource__c(Name = 'Retired', Resource_Code__c = 'old', Dimension__c = 'corecs',
                Difficulty__c = 1, Effort_Minutes__c = 1, Is_Active__c = false)
        };
    }

    private static Learning_Resource__c res(String code, String dim, Integer difficulty) {
        return new Learning_Resource__c(Name = 'Res ' + code, Resource_Code__c = code, Dimension__c = dim,
            Difficulty__c = difficulty, Effort_Minutes__c = 60, Resource_Type__c = 'practice',
            URL__c = 'https://example.com/' + code, Is_Active__c = true);
    }

    @IsTest
    static void buildsEightActionsOverFourWeeksFromGaps() {
        ActionPlanService.Plan plan = ActionPlanService.getPlan(null);

        Assert.areEqual(8, plan.total);
        Assert.areEqual(0, plan.completed);
        Assert.areEqual('Res cs-1', plan.items[0].title, 'Most severe gap first');
        Assert.areEqual(1, plan.items[0].week);
        Assert.areEqual(4, plan.items[7].week);
        for (ActionPlanService.PlanItem item : plan.items) {
            Assert.areEqual('Pending', item.status);
            Assert.areNotEqual('Retired', item.title, 'Inactive resources are never used');
            Assert.isNotNull(item.reason);
        }
    }

    @IsTest
    static void difficultyFollowsTheStudentsLevel() {
        ActionPlanService.Plan plan = ActionPlanService.getPlan(null);
        // Coding 50 -> intermediate (2) first; the beginner one only in the second pass.
        Integer intermediateAt = -1;
        Integer beginnerAt = -1;
        for (Integer i = 0; i < plan.items.size(); i++) {
            if (plan.items[i].title == 'Res cod-2') intermediateAt = i;
            if (plan.items[i].title == 'Res cod-1') beginnerAt = i;
        }
        Assert.isTrue(intermediateAt >= 0 && beginnerAt > intermediateAt);
    }

    @IsTest
    static void completedItemsSurviveARefreshAndAreNotRepeated() {
        ActionPlanService.Plan plan = ActionPlanService.getPlan(null);
        Id first = plan.items[0].itemId;

        plan = ActionPlanService.updateStatus(first, ActionPlanService.STATUS_COMPLETED);
        Assert.areEqual(1, plan.completed);
        Assert.areEqual(13, plan.percentComplete);

        // Pending items are rebuilt (up to 8 new); the completed one is kept on top.
        plan = ActionPlanService.refreshPlan(null);
        Assert.areEqual(1, plan.completed);
        Assert.areEqual(9, plan.total);
        Set<String> titles = new Set<String>();
        for (ActionPlanService.PlanItem item : plan.items) {
            Assert.isTrue(titles.add(item.title), 'Duplicate resource: ' + item.title);
        }
        Action_Item__c done = [SELECT Status__c, Completed_On__c FROM Action_Item__c WHERE Id = :first];
        Assert.areEqual('Completed', done.Status__c);
        Assert.isNotNull(done.Completed_On__c);
    }

    @IsTest
    static void refreshingDoesNotHideOverdueTasks() {
        ActionPlanService.Plan plan = ActionPlanService.getPlan(null);
        Id late = plan.items[0].itemId;
        Date wasDue = Date.today().addDays(-3);
        update new Action_Item__c(Id = late, Due_Date__c = wasDue);

        plan = ActionPlanService.refreshPlan(null);

        Assert.areEqual(8, plan.total, 'The overdue task still takes one of the eight places');
        Action_Item__c kept = [SELECT Due_Date__c, Status__c FROM Action_Item__c WHERE Id = :late];
        Assert.areEqual(wasDue, kept.Due_Date__c);
        Assert.areEqual('Pending', kept.Status__c);
    }

    @IsTest
    static void inProgressCanBeSetAndUnknownStatusIsRejected() {
        ActionPlanService.Plan plan = ActionPlanService.getPlan(null);
        plan = ActionPlanService.updateStatus(plan.items[1].itemId, ActionPlanService.STATUS_IN_PROGRESS);
        Assert.areEqual('In Progress', plan.items[1].status);
        try {
            ActionPlanService.updateStatus(plan.items[1].itemId, 'Skipped');
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void studentCannotOpenAnotherStudentsPlan() {
        Student_Profile__c other = new Student_Profile__c(Name = 'Other', USN__c = 'R23PLAN002',
            Email__c = 'other@example.com', Profile_Status__c = 'Incomplete');
        insert other;
        try {
            ActionPlanService.getPlan(other.Id);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void staffCanOpenAnyPlanButMustNameTheStudent() {
        Student_Profile__c s = [SELECT Id FROM Student_Profile__c WHERE USN__c = 'R23PLAN001'];
        update new Student_Profile__c(Id = s.Id, Student_User__c = null);

        Assert.areEqual(8, ActionPlanService.getPlan(s.Id).total);
        try {
            ActionPlanService.getPlan(null);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void geminiPromptIsGroundedInTheCatalogue() {
        String catalogue = PlacementRecommendationService.catalogueText();
        Assert.isTrue(catalogue.contains('Res sql-1'));
        Assert.isFalse(catalogue.contains('Retired'), 'Inactive resources are not offered to Gemini');

        AI_Analysis__c analysis = new AI_Analysis__c(Readiness_Score_Snapshot__c = 40,
            Key_Strengths__c = 'None', Identified_Skill_Gaps__c = 'SQL | Missing');
        String prompt = PlacementRecommendationService.buildPrompt('Software Developer', analysis, catalogue);
        Assert.isTrue(prompt.contains('approved catalogue'));
        Assert.isTrue(prompt.contains('Res sql-1'));
    }
}
