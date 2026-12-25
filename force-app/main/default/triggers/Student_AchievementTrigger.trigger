trigger Student_AchievementTrigger on Student_Achievement__c (after insert, after update, after delete, after undelete) {
    ReadinessTriggerHandler.onEvidenceChange(Trigger.new, Trigger.old);
}
