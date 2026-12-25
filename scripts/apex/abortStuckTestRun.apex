// Aborts the test classes still waiting or running in the stuck run, so a new run can start.
List<ApexTestQueueItem> stuck = [
    SELECT Id, ApexClass.Name, Status FROM ApexTestQueueItem
    WHERE ParentJobId = '707fj00001W0ttAAAR' AND Status IN ('Queued', 'Preparing', 'Processing', 'Holding')
];
for (ApexTestQueueItem item : stuck) {
    System.debug('ABORTING ' + item.ApexClass.Name + ' | ' + item.Status);
    item.Status = 'Aborted';
}
update stuck;
System.debug('ABORTED ' + stuck.size());
