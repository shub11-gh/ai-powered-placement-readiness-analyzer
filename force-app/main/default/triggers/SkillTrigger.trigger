trigger SkillTrigger on Skill__c (after insert, after update, after delete, after undelete) {
    ReadinessTriggerHandler.onEvidenceChange(Trigger.new, Trigger.old);
}
