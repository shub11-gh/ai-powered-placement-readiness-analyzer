/**
 * Personalised 4-week action plan, ported from the PlaceReady Python recommender
 * (placeready/app/resources.py recommend() and service.py refresh_plan()).
 *
 * For each readiness gap (ranked by ReadinessScoringService) pick a catalogue resource
 * in the same area at a fitting difficulty: below 45 -> beginner, below 70 -> intermediate,
 * otherwise advanced. Two actions per week, at most eight. Rebuilding the plan replaces only
 * Pending items that are not overdue; In Progress, Completed and overdue items are kept and their
 * resources never repeated, so refreshing the plan cannot hide work that is late.
 *
 * Access rule (PortalController.resolveStudent): a student sees only their own plan,
 * a mentor their mentees' plans, a coordinator anyone's.
 */
public without sharing class ActionPlanService {

    public static final String STATUS_PENDING = 'Pending';
    public static final String STATUS_IN_PROGRESS = 'In Progress';
    public static final String STATUS_COMPLETED = 'Completed';
    private static final Integer MAX_ITEMS = 8;
    private static final Integer ITEMS_PER_WEEK = 2;

    public class PlanItem {
        @AuraEnabled public Id itemId { get; set; }
        @AuraEnabled public Integer week { get; set; }
        @AuraEnabled public String title { get; set; }
        @AuraEnabled public String url { get; set; }
        @AuraEnabled public String resourceType { get; set; }
        @AuraEnabled public Integer minutes { get; set; }
        @AuraEnabled public String area { get; set; }
        @AuraEnabled public String reason { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Date dueDate { get; set; }
    }

    public class Plan {
        @AuraEnabled public Id studentId { get; set; }
        @AuraEnabled public Integer total { get; set; }
        @AuraEnabled public Integer completed { get; set; }
        @AuraEnabled public Integer percentComplete { get; set; }
        @AuraEnabled public List<PlanItem> items { get; set; }
    }

    // ------------------------------------------------------------------ API for the LWC

    /** Returns the plan, building it first if the student has none yet. */
    @AuraEnabled
    public static Plan getPlan(Id studentId) {
        Id sid = resolveStudent(studentId);
        if ([SELECT COUNT() FROM Action_Item__c WHERE Student_Profile__c = :sid] == 0) {
            rebuild(sid);
        }
        return loadPlan(sid);
    }

    /** Rebuilds the pending part of the plan from the student's current gaps. */
    @AuraEnabled
    public static Plan refreshPlan(Id studentId) {
        Id sid = resolveStudent(studentId);
        rebuild(sid);
        return loadPlan(sid);
    }

    @AuraEnabled
    public static Plan updateStatus(Id itemId, String status) {
        if (!new Set<String>{ STATUS_PENDING, STATUS_IN_PROGRESS, STATUS_COMPLETED }.contains(status)) {
            throw new AuraHandledException('Unknown status.');
        }
        List<Action_Item__c> items = [
            SELECT Id, Student_Profile__c FROM Action_Item__c WHERE Id = :itemId LIMIT 1
        ];
        if (items.isEmpty()) {
            throw new AuraHandledException('Action item not found.');
        }
        Id sid = resolveStudent(items[0].Student_Profile__c);
        update as system new Action_Item__c(
            Id = itemId,
            Status__c = status,
            Completed_On__c = status == STATUS_COMPLETED ? Datetime.now() : null
        );
        return loadPlan(sid);
    }

    // ------------------------------------------------------------------ plan building

    public static void rebuild(Id studentId) {
        delete as system [SELECT Id FROM Action_Item__c
                WHERE Student_Profile__c = :studentId AND Status__c = :STATUS_PENDING
                AND (Due_Date__c = null OR Due_Date__c >= TODAY)];

        // Resources already started, finished or overdue are never suggested again.
        Set<Id> used = new Set<Id>();
        Integer stillOpen = 0;
        for (Action_Item__c keptItem : [SELECT Learning_Resource__c, Status__c FROM Action_Item__c
                                         WHERE Student_Profile__c = :studentId]) {
            if (keptItem.Learning_Resource__c != null) {
                used.add(keptItem.Learning_Resource__c);
            }
            if (keptItem.Status__c != STATUS_COMPLETED) {
                stillOpen++;
            }
        }
        // Started and overdue tasks still count towards the eight, so the plan never grows
        // past eight open tasks. Finished tasks stay listed as a record of progress.
        Integer room = Math.max(0, MAX_ITEMS - stillOpen);

        ReadinessScoringService.Result r =
            ReadinessScoringService.calculate(new Set<Id>{ studentId }).get(studentId);
        if (r == null) {
            return;
        }

        List<Learning_Resource__c> catalogue = [
            SELECT Id, Name, Dimension__c, Difficulty__c, Effort_Minutes__c
            FROM Learning_Resource__c
            WHERE Is_Active__c = true AND Dimension__c != null
            ORDER BY Effort_Minutes__c ASC NULLS LAST, Name
        ];

        List<Action_Item__c> picks = recommend(studentId, r, catalogue, used, room);

        Date start = Date.today();
        for (Integer i = 0; i < picks.size(); i++) {
            Integer week = 1 + i / ITEMS_PER_WEEK;
            picks[i].Week__c = week;
            picks[i].Due_Date__c = start.addDays(7 * week);
        }
        if (!picks.isEmpty()) {
            insert as system picks;
        }
    }

    /**
     * Two passes over the ranked gaps: first one resource per gap, then a second one,
     * so the most severe gaps are covered first. Matching is by area and closest difficulty,
     * shortest effort breaking ties.
     */
    @TestVisible
    private static List<Action_Item__c> recommend(
        Id studentId,
        ReadinessScoringService.Result r,
        List<Learning_Resource__c> catalogue,
        Set<Id> used,
        Integer limitCount
    ) {
        List<Action_Item__c> picks = new List<Action_Item__c>();
        for (Integer pass = 0; pass < 2 && picks.size() < limitCount; pass++) {
            for (ReadinessScoringService.Gap g : r.gaps) {
                if (picks.size() >= limitCount) {
                    break;
                }
                Decimal basis = g.score != null ? g.score : 30.0;
                Integer want = basis < 45 ? 1 : (basis < 70 ? 2 : 3);

                Learning_Resource__c best = null;
                Decimal bestDistance = null;
                for (Learning_Resource__c res : catalogue) {
                    if (res.Dimension__c != g.dimension || used.contains(res.Id)) {
                        continue;
                    }
                    Decimal distance = Math.abs((res.Difficulty__c == null ? 1.0 : res.Difficulty__c) - want);
                    if (best == null || distance < bestDistance) {
                        best = res;
                        bestDistance = distance;
                    }
                }
                if (best == null) {
                    continue;
                }
                used.add(best.Id);
                picks.add(new Action_Item__c(
                    Student_Profile__c = studentId,
                    Learning_Resource__c = best.Id,
                    Name = best.Name.left(80),
                    Dimension__c = g.dimension,
                    Reason__c = (g.label + ': ' + g.note).left(255),
                    Status__c = STATUS_PENDING,
                    Source__c = 'Recommender'
                ));
            }
        }
        return picks;
    }

    // ------------------------------------------------------------------ helpers

    private static Plan loadPlan(Id studentId) {
        Plan p = new Plan();
        p.studentId = studentId;
        p.items = new List<PlanItem>();
        p.total = 0;
        p.completed = 0;
        for (Action_Item__c a : [
            SELECT Id, Name, Week__c, Status__c, Reason__c, Dimension__c, Due_Date__c,
                   Learning_Resource__r.Name, Learning_Resource__r.URL__c,
                   Learning_Resource__r.Resource_Type__c, Learning_Resource__r.Effort_Minutes__c
            FROM Action_Item__c
            WHERE Student_Profile__c = :studentId
            ORDER BY Week__c ASC NULLS LAST, CreatedDate ASC, Id ASC
        ]) {
            PlanItem i = new PlanItem();
            i.itemId = a.Id;
            i.week = a.Week__c == null ? null : a.Week__c.intValue();
            i.title = a.Learning_Resource__r.Name != null ? a.Learning_Resource__r.Name : a.Name;
            i.url = a.Learning_Resource__r.URL__c;
            i.resourceType = a.Learning_Resource__r.Resource_Type__c;
            i.minutes = a.Learning_Resource__r.Effort_Minutes__c == null
                ? null : a.Learning_Resource__r.Effort_Minutes__c.intValue();
            i.area = ReadinessScoringService.DIMENSION_LABELS.get(a.Dimension__c);
            i.reason = a.Reason__c;
            i.status = a.Status__c;
            i.dueDate = a.Due_Date__c;
            p.items.add(i);
            p.total++;
            if (a.Status__c == STATUS_COMPLETED) {
                p.completed++;
            }
        }
        p.percentComplete = p.total == 0
            ? 0 : (100.0 * p.completed / p.total).setScale(0, RoundingMode.HALF_UP).intValue();
        return p;
    }

    /** Same access rule as the rest of the portal (PortalController.resolveStudent). */
    @TestVisible
    private static Id resolveStudent(Id requestedId) {
        return PortalController.resolveStudent(requestedId);
    }
}
