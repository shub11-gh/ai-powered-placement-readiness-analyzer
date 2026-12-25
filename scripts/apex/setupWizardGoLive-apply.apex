// Run once after deploying the setup wizard.
// 1. Students who already use the portal skip setup: Completed, Placement track. Their answers stay as they are.
// 2. Each role gets the setup interests it matches, so Foundation students see matching roles first.
// The new fields are set by name, so the script runs even before field-level access is given.
ReadinessAlerts.muted = true;

List<Student_Profile__c> students = new List<Student_Profile__c>();
for (SObject s : Database.query('SELECT Id, Setup_Status__c FROM Student_Profile__c')) {
    if (String.isBlank((String) s.get('Setup_Status__c'))) {
        Student_Profile__c p = new Student_Profile__c(Id = s.Id);
        p.put('Setup_Status__c', 'Completed');
        p.put('Setup_Step__c', 7);
        p.put('Track__c', 'Placement');
        students.add(p);
    }
}
update students;
System.debug('Students marked as set up: ' + students.size());

Map<String, String> tags = new Map<String, String>{
    'Software Developer' => 'Web Development;Mobile Apps;AI and Machine Learning;Core Engineering',
    'Data Analyst' => 'Data and Analytics;AI and Machine Learning',
    'Cloud Engineer' => 'Cloud and DevOps;Cybersecurity;Embedded and IoT',
    'Salesforce Developer' => 'CRM and Salesforce;Web Development',
    'Test Engineer' => 'Testing and Quality;Web Development'
};
List<Job_Role__c> roles = [SELECT Id, Name FROM Job_Role__c WHERE Name IN :tags.keySet()];
for (Job_Role__c r : roles) {
    r.put('Interest_Tags__c', tags.get(r.Name));
}
update roles;
System.debug('Roles tagged: ' + roles.size() + ' of ' + tags.size());
