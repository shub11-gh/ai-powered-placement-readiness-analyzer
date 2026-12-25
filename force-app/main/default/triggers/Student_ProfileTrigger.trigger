trigger Student_ProfileTrigger on Student_Profile__c (before insert, before update, after insert, after update) {
    if (Trigger.isBefore) {
        ReadinessTriggerHandler.enforceOneRolePerPerson(Trigger.new, Trigger.oldMap);
        ReadinessTriggerHandler.assignOwner(Trigger.new, Trigger.oldMap);
    } else {
        ReadinessTriggerHandler.shareWithMentor(Trigger.new, Trigger.oldMap);
        ReadinessTriggerHandler.onProfileChange(Trigger.new, Trigger.oldMap);
    }
}
