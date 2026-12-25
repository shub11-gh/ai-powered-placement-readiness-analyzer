// Step 2 of 2: loads a 10-student demo cohort with a realistic spread of readiness bands,
// three dated score snapshots each (for the trend chart), and links the demo users from step 1.
// Run:  sf apex run --file scripts/apex/seedDemoStudents.apex --target-org PlacementOrg
// Safe to re-run: students that already have test results are not loaded twice; links are refreshed.

List<Map<String, Object>> cohort = new List<Map<String, Object>>{
    new Map<String, Object>{ 'name' => 'Aarav Sharma', 'usn' => 'R23DEMO01', 'branch' => 'Computer Science and Engineering', 'role' => 'Software Developer', 'cgpa' => 9.1, 'github' => true, 'linkedin' => true, 'projects' => 3, 'internships' => 2, 'certs' => 2, 'tests' => new Map<String, Object>{ 'Programming' => 92, 'Data Structures and Algorithms' => 88, 'DBMS and SQL' => 80, 'Aptitude' => 85, 'Communication' => 82, 'Technical Fundamentals' => 86 }, 'skills' => new List<String>{ 'Programming:90', 'Problem Solving:88' } },
    new Map<String, Object>{ 'name' => 'Diya Nair', 'usn' => 'R23DEMO02', 'branch' => 'Information Science and Engineering', 'role' => 'Data Analyst', 'cgpa' => 8.8, 'github' => true, 'linkedin' => true, 'projects' => 2, 'internships' => 2, 'certs' => 3, 'tests' => new Map<String, Object>{ 'Programming' => 78, 'DBMS and SQL' => 94, 'Aptitude' => 88, 'Communication' => 85, 'Technical Fundamentals' => 76 }, 'skills' => new List<String>{ 'Database:92', 'Data Analytics:90' } },
    new Map<String, Object>{ 'name' => 'Rohan Kulkarni', 'usn' => 'R23DEMO03', 'branch' => 'Computer Science and Engineering', 'role' => 'Salesforce Developer', 'cgpa' => 8.2, 'github' => true, 'linkedin' => true, 'projects' => 2, 'internships' => 1, 'certs' => 2, 'tests' => new Map<String, Object>{ 'Programming' => 74, 'DBMS and SQL' => 80, 'Aptitude' => 70, 'Communication' => 76, 'Technical Fundamentals' => 68 }, 'skills' => new List<String>{ 'Programming:75', 'Database:78' } },
    new Map<String, Object>{ 'name' => 'Ananya Rao', 'usn' => 'R23DEMO04', 'branch' => 'Artificial Intelligence and Machine Learning', 'role' => 'Cloud Engineer', 'cgpa' => 8.0, 'github' => true, 'linkedin' => false, 'projects' => 2, 'internships' => 1, 'certs' => 1, 'tests' => new Map<String, Object>{ 'Programming' => 70, 'DBMS and SQL' => 66, 'Aptitude' => 72, 'Communication' => 68, 'Technical Fundamentals' => 78 }, 'skills' => new List<String>{ 'Cloud Computing:74' } },
    new Map<String, Object>{ 'name' => 'Karthik Iyer', 'usn' => 'R23DEMO05', 'branch' => 'Electronics and Communication Engineering', 'role' => 'Test Engineer', 'cgpa' => 7.4, 'github' => true, 'linkedin' => true, 'projects' => 1, 'internships' => 1, 'certs' => 1, 'tests' => new Map<String, Object>{ 'Programming' => 58, 'DBMS and SQL' => 62, 'Aptitude' => 60, 'Communication' => 66, 'Technical Fundamentals' => 55 }, 'skills' => new List<String>{ 'Software Testing:60' } },
    new Map<String, Object>{ 'name' => 'Sneha Patil', 'usn' => 'R23DEMO06', 'branch' => 'Computer Science and Engineering', 'role' => 'Software Developer', 'cgpa' => 7.6, 'github' => true, 'linkedin' => false, 'projects' => 1, 'internships' => 0, 'certs' => 1, 'tests' => new Map<String, Object>{ 'Programming' => 55, 'Data Structures and Algorithms' => 48, 'DBMS and SQL' => 60, 'Aptitude' => 62, 'Communication' => 58 }, 'skills' => new List<String>{ 'Programming:58' } },
    new Map<String, Object>{ 'name' => 'Vikram Reddy', 'usn' => 'R23DEMO07', 'branch' => 'Information Science and Engineering', 'role' => 'Data Analyst', 'cgpa' => 7.0, 'github' => false, 'linkedin' => true, 'projects' => 1, 'internships' => 0, 'certs' => 0, 'tests' => new Map<String, Object>{ 'Programming' => 45, 'DBMS and SQL' => 52, 'Aptitude' => 58, 'Communication' => 55 }, 'skills' => new List<String>{  } },
    new Map<String, Object>{ 'name' => 'Meera Joshi', 'usn' => 'R23DEMO08', 'branch' => 'Electrical and Electronics Engineering', 'role' => 'Software Developer', 'cgpa' => 6.5, 'github' => false, 'linkedin' => false, 'projects' => 0, 'internships' => 0, 'certs' => 1, 'tests' => new Map<String, Object>{ 'Programming' => 32, 'Data Structures and Algorithms' => 28, 'Aptitude' => 40, 'Communication' => 45 }, 'skills' => new List<String>{  } },
    new Map<String, Object>{ 'name' => 'Arjun Menon', 'usn' => 'R23DEMO09', 'branch' => 'Mechanical Engineering', 'role' => 'Cloud Engineer', 'cgpa' => 6.2, 'github' => false, 'linkedin' => false, 'projects' => 0, 'internships' => 0, 'certs' => 0, 'tests' => new Map<String, Object>{ 'Programming' => 30, 'Aptitude' => 42, 'Technical Fundamentals' => 35 }, 'skills' => new List<String>{  } },
    new Map<String, Object>{ 'name' => 'Priya Desai', 'usn' => 'R23DEMO10', 'branch' => 'Computer Science and Engineering', 'role' => 'Not Decided', 'cgpa' => 7.8, 'github' => true, 'linkedin' => true, 'projects' => 1, 'internships' => 1, 'certs' => 0, 'tests' => new Map<String, Object>{ 'Programming' => 66, 'DBMS and SQL' => 58, 'Aptitude' => 70, 'Communication' => 72 }, 'skills' => new List<String>{ 'Programming:65' } }
};
Map<String, String> skillName = new Map<String, String>{
    'Programming' => 'Java', 'Problem Solving' => 'Problem Solving', 'Database' => 'SQL',
    'Data Analytics' => 'Data Analysis', 'Cloud Computing' => 'AWS', 'Software Testing' => 'Selenium'
};

// Demo tests (inactive, so they never appear in the live test list)
List<String> categories = new List<String>{ 'Programming', 'Data Structures and Algorithms', 'DBMS and SQL',
    'Aptitude', 'Communication', 'Technical Fundamentals' };
Map<String, Assessment__c> testByCategory = new Map<String, Assessment__c>();
for (Assessment__c a : [SELECT Id, Assessment_Category__c FROM Assessment__c WHERE Name LIKE 'Demo - %']) {
    testByCategory.put(a.Assessment_Category__c, a);
}
List<Assessment__c> newTests = new List<Assessment__c>();
for (String c : categories) {
    if (!testByCategory.containsKey(c)) {
        Assessment__c a = new Assessment__c(Name = 'Demo - ' + c, Assessment_Category__c = c,
            Maximum_Marks__c = 100, Duration_Minutes__c = 30, Is_Active__c = false);
        newTests.add(a);
        testByCategory.put(c, a);
    }
}
insert newTests;

// Profiles
Set<String> usns = new Set<String>();
for (Map<String, Object> s : cohort) { usns.add((String) s.get('usn')); }
Map<String, Student_Profile__c> byUsn = new Map<String, Student_Profile__c>();
for (Student_Profile__c p : [SELECT Id, USN__c, Assessment_Count__c FROM Student_Profile__c WHERE USN__c IN :usns]) {
    byUsn.put(p.USN__c, p);
}
List<Student_Profile__c> newProfiles = new List<Student_Profile__c>();
for (Map<String, Object> s : cohort) {
    if (byUsn.containsKey((String) s.get('usn'))) { continue; }
    String name = (String) s.get('name');
    Student_Profile__c p = new Student_Profile__c(
        Name = name, USN__c = (String) s.get('usn'),
        Email__c = name.toLowerCase().replace(' ', '.') + '@students.example.edu',
        Branch__c = (String) s.get('branch'), Target_Job_Role__c = (String) s.get('role'),
        CGPA__c = Decimal.valueOf(String.valueOf(s.get('cgpa'))), Graduation_Year__c = 2027, Profile_Status__c = 'Verified',
        GitHub_URL__c = (Boolean) s.get('github') ? 'https://github.com/' + name.split(' ')[0].toLowerCase() : null,
        LinkedIn_URL__c = (Boolean) s.get('linkedin') ? 'https://www.linkedin.com/in/' + name.toLowerCase().replace(' ', '-') : null);
    newProfiles.add(p);
    byUsn.put(p.USN__c, p);
}
insert newProfiles;

Set<Id> fresh = new Set<Id>();
for (Student_Profile__c p : newProfiles) { fresh.add(p.Id); }
for (Student_Profile__c p : byUsn.values()) {
    if (p.Assessment_Count__c == 0) { fresh.add(p.Id); }
}

// Phase 1 (3 weeks ago): first attempts, 15 points lower
List<Assessment_Result__c> early = new List<Assessment_Result__c>();
List<Assessment_Result__c> latest = new List<Assessment_Result__c>();
List<Skill__c> skills = new List<Skill__c>();
List<Student_Achievement__c> achievements = new List<Student_Achievement__c>();
for (Map<String, Object> s : cohort) {
    Student_Profile__c p = byUsn.get((String) s.get('usn'));
    if (!fresh.contains(p.Id)) { continue; }
    Map<String, Object> tests = (Map<String, Object>) s.get('tests');
    for (String c : tests.keySet()) {
        Decimal marks = Decimal.valueOf(String.valueOf(tests.get(c)));
        early.add(new Assessment_Result__c(Student_Profile__c = p.Id, Assessment__c = testByCategory.get(c).Id,
            Marks_Obtained__c = Math.max(10.0, marks - 15), Attempt_Date__c = Date.today().addDays(-21)));
        latest.add(new Assessment_Result__c(Student_Profile__c = p.Id, Assessment__c = testByCategory.get(c).Id,
            Marks_Obtained__c = marks, Attempt_Date__c = Date.today().addDays(-2)));
    }
    for (String entry : (List<String>) s.get('skills')) {
        String cat = entry.substringBefore(':');
        skills.add(new Skill__c(Student_Profile__c = p.Id, Name = skillName.get(cat), Skill_Name__c = skillName.get(cat),
            Skill_Category__c = cat, Proficiency_Score__c = Decimal.valueOf(entry.substringAfter(':')),
            Evidence_Status__c = 'Verified', Last_Verified_Date__c = Date.today().addDays(-10),
            Evidence_Source__c = 'Internal Assessment'));
    }
    Map<String, Integer> counts = new Map<String, Integer>{ 'Project' => (Integer) s.get('projects'),
        'Internship' => (Integer) s.get('internships'), 'Certification' => (Integer) s.get('certs') };
    for (String t : counts.keySet()) {
        for (Integer i = 1; i <= counts.get(t); i++) {
            String title = t + ' ' + i;
            achievements.add(new Student_Achievement__c(Student_Profile__c = p.Id, Name = title, Title__c = title,
                Achievement_Type__c = t, Verification_Status__c = 'Verified',
                Start_Date__c = Date.today().addMonths(-6), End_Date__c = Date.today().addMonths(-3)));
        }
    }
}

insert early;
List<Readiness_Assessment__c> snaps = [SELECT Id FROM Readiness_Assessment__c WHERE Student_Profile__c IN :fresh];
for (Readiness_Assessment__c r : snaps) { r.Assessed_On__c = Datetime.now().addDays(-21); }
update snaps;

// Phase 2 (10 days ago): mentor-verified skills and achievements
insert skills;
insert achievements;
snaps = [SELECT Id FROM Readiness_Assessment__c WHERE Student_Profile__c IN :fresh AND Assessed_On__c > :Datetime.now().addDays(-1)];
for (Readiness_Assessment__c r : snaps) { r.Assessed_On__c = Datetime.now().addDays(-10); }
update snaps;

// Phase 3 (now): latest attempts
insert latest;

// Link the demo users from step 1 (each becomes the owner of their own profile)
String orgSuffix = UserInfo.getOrganizationId().left(15).toLowerCase();
Map<String, Id> userByUsername = new Map<String, Id>();
for (User u : [SELECT Id, Username FROM User WHERE Username LIKE '%@placement.demo' AND IsActive = true]) {
    userByUsername.put(u.Username, u.Id);
}
List<Student_Profile__c> links = new List<Student_Profile__c>();
for (Map<String, Object> s : cohort) {
    String username = ((String) s.get('name')).toLowerCase().replace(' ', '.') + '.' + orgSuffix + '@placement.demo';
    if (userByUsername.containsKey(username)) {
        links.add(new Student_Profile__c(Id = byUsn.get((String) s.get('usn')).Id, Student_User__c = userByUsername.get(username)));
    }
}
update links;

for (Student_Profile__c p : [SELECT Name, Readiness_Role__c, Readiness_Score__c, Readiness_Band__c, Student_User__r.Username
                             FROM Student_Profile__c WHERE USN__c IN :usns ORDER BY Readiness_Score__c DESC NULLS LAST]) {
    System.debug(LoggingLevel.WARN, p.Name + ' | ' + p.Readiness_Role__c + ' | ' + p.Readiness_Score__c + ' | ' +
        p.Readiness_Band__c + ' | login: ' + (p.Student_User__r == null ? '-' : p.Student_User__r.Username));
}
System.debug(LoggingLevel.WARN, 'Loaded ' + fresh.size() + ' new students; linked ' + links.size() + ' users.');
