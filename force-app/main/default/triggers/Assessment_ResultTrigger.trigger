trigger Assessment_ResultTrigger on Assessment_Result__c (after insert, after update, after delete, after undelete) {
    ReadinessTriggerHandler.onEvidenceChange(Trigger.new, Trigger.old);
}
