// Step 2 of 2: assigns the demo mentors (Kavya Hegde: R23DEMO01-05, Rahul Verma: R23DEMO06-10)
// and puts a few items in the verification queue for the demo. Safe to re-run.
// Run:  sf apex run --file scripts/apex/assignMentors.apex --target-org PlacementOrg

String orgSuffix = UserInfo.getOrganizationId().left(15).toLowerCase();
Map<String, Id> mentorByName = new Map<String, Id>();
for (User u : [SELECT Id, FirstName, Username FROM User WHERE Username LIKE '%.mentor.%@placement.demo' AND IsActive = true]) {
    mentorByName.put(u.FirstName, u.Id);
}
if (mentorByName.size() < 2) {
    System.debug(LoggingLevel.WARN, 'Run createDemoMentorUsers.apex first. Mentors found: ' + mentorByName.keySet());
    return;
}

List<Student_Profile__c> updates = new List<Student_Profile__c>();
Map<String, Id> idByUsn = new Map<String, Id>();
for (Student_Profile__c p : [SELECT Id, USN__c FROM Student_Profile__c WHERE USN__c LIKE 'R23DEMO%']) {
    Integer n = Integer.valueOf(p.USN__c.right(2));
    updates.add(new Student_Profile__c(Id = p.Id, Mentor__c = n <= 5 ? mentorByName.get('Kavya') : mentorByName.get('Rahul')));
    idByUsn.put(p.USN__c, p.Id);
}
update updates;

// Demo queue: two skills and a certification waiting for verification
List<Skill__c> skills = new List<Skill__c>();
if ([SELECT COUNT() FROM Skill__c WHERE Student_Profile__c = :idByUsn.get('R23DEMO03') AND Skill_Name__c = 'Apex'] == 0) {
    skills.add(new Skill__c(Student_Profile__c = idByUsn.get('R23DEMO03'), Name = 'Apex', Skill_Name__c = 'Apex',
        Skill_Category__c = 'Programming', Skill_Level__c = 'Intermediate', Proficiency_Score__c = 72,
        Evidence_Source__c = 'Self Reported', Evidence_URL__c = 'https://trailhead.salesforce.com',
        Evidence_Status__c = 'Pending Verification'));
}
if ([SELECT COUNT() FROM Skill__c WHERE Student_Profile__c = :idByUsn.get('R23DEMO06') AND Skill_Name__c = 'Python'] == 0) {
    skills.add(new Skill__c(Student_Profile__c = idByUsn.get('R23DEMO06'), Name = 'Python', Skill_Name__c = 'Python',
        Skill_Category__c = 'Programming', Skill_Level__c = 'Intermediate', Proficiency_Score__c = 70,
        Evidence_Source__c = 'GitHub', Evidence_URL__c = 'https://github.com/sneha',
        Evidence_Status__c = 'Pending Verification'));
}
insert skills;
if ([SELECT COUNT() FROM Student_Achievement__c WHERE Student_Profile__c = :idByUsn.get('R23DEMO05') AND Title__c = 'ISTQB Foundation Level'] == 0) {
    insert new Student_Achievement__c(Student_Profile__c = idByUsn.get('R23DEMO05'), Name = 'ISTQB Foundation Level',
        Title__c = 'ISTQB Foundation Level', Achievement_Type__c = 'Certification', Organization__c = 'ISTQB',
        Verification_Status__c = 'Pending Verification');
}

for (Student_Profile__c p : [SELECT Name, Mentor__r.Name FROM Student_Profile__c WHERE USN__c LIKE 'R23DEMO%' ORDER BY USN__c]) {
    System.debug(LoggingLevel.WARN, p.Name + ' -> mentor ' + p.Mentor__r.Name);
}
System.debug(LoggingLevel.WARN, 'Mentors assigned: ' + updates.size() + '. Queue items added: ' + skills.size());
