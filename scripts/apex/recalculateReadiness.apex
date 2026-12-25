// One-off: score every existing student with the new readiness engine.
// Run:  sf apex run --file scripts/apex/recalculateReadiness.apex --target-org PlacementOrg
Set<Id> ids = new Map<Id, Student_Profile__c>([SELECT Id FROM Student_Profile__c LIMIT 200]).keySet();
Map<Id, ReadinessScoringService.Result> results = ReadinessScoringService.recalculate(ids);
for (ReadinessScoringService.Result r : results.values()) {
    System.debug(LoggingLevel.WARN, r.studentId + ' | ' + r.role + ' (' + r.roleSource + ') | score ' +
        r.score + ' | ' + r.band + ' | coverage ' + r.coverage + '%');
}
System.debug(LoggingLevel.WARN, 'Scored ' + results.size() + ' students.');
