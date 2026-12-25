// Read-only. Shows what setupWizardGoLive-apply.apex will change.
// The new fields are read by name (dynamic SOQL), so the script also runs when the
// running user cannot see them yet (new fields start with no field-level access).
for (SObject s : Database.query('SELECT Name, USN__c, Graduation_Year__c, Setup_Status__c, Track__c, Readiness_Band__c, Student_User__r.Username FROM Student_Profile__c ORDER BY USN__c')) {
    SObject u = s.getSObject('Student_User__r');
    System.debug('STUDENT ' + s.get('USN__c') + ' | ' + s.get('Name') + ' | grad ' + s.get('Graduation_Year__c')
        + ' | setup ' + s.get('Setup_Status__c') + ' | track ' + s.get('Track__c') + ' | band ' + s.get('Readiness_Band__c')
        + ' | login ' + (u == null ? '-' : String.valueOf(u.get('Username'))));
}
for (SObject r : Database.query('SELECT Name, Is_Active__c, Interest_Tags__c FROM Job_Role__c ORDER BY Name')) {
    System.debug('ROLE ' + r.get('Name') + ' | active ' + r.get('Is_Active__c') + ' | tags ' + r.get('Interest_Tags__c'));
}
// Tests per foundation area (an area with no active test shows "No test yet").
Map<Id, Integer> questions = new Map<Id, Integer>();
for (AggregateResult ar : [SELECT Assessment__c a, COUNT(Id) n FROM Assessment_Question__c WHERE Is_Active__c = true GROUP BY Assessment__c]) {
    questions.put((Id) ar.get('a'), (Integer) ar.get('n'));
}
for (Assessment__c a : [SELECT Id, Name, Assessment_Category__c, Is_Active__c FROM Assessment__c ORDER BY Assessment_Category__c, Name]) {
    System.debug('TEST ' + a.Assessment_Category__c + ' | ' + a.Name + ' | active ' + a.Is_Active__c
        + ' | questions ' + (questions.containsKey(a.Id) ? questions.get(a.Id) : 0));
}
