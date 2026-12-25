// Schedules the daily overdue-action email (8 AM, org time zone). Safe to re-run.
// Run:  sf apex run --file scripts/apex/scheduleAlerts.apex --target-org PlacementOrg
String name = 'Placement overdue action digest';
List<CronTrigger> existing = [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :name];
if (existing.isEmpty()) {
    System.schedule(name, '0 0 8 * * ?', new OverdueActionDigest());
    System.debug(LoggingLevel.WARN, 'Scheduled: ' + name);
} else {
    System.debug(LoggingLevel.WARN, 'Already scheduled: ' + name);
}
