/**
 * Daily email about overdue action-plan items.
 * Schedule once:  scripts/apex/scheduleAlerts.apex  (runs every day at 8 AM).
 */
public with sharing class OverdueActionDigest implements Schedulable {
    public void execute(SchedulableContext context) {
        ReadinessAlerts.send(ReadinessAlerts.buildOverdueEmails());
    }
}
