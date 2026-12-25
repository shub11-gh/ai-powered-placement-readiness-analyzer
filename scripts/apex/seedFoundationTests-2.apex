// Creates six foundation tests (10 questions, 15 minutes each) for the six foundation areas,
// switches off the three near-empty tests (their old results stay), and adds the missing
// Salesforce Developer job role with its key skills. Safe to run twice: existing items are skipped.
Map<String, Assessment__c> existing = new Map<String, Assessment__c>();
for (Assessment__c a : [SELECT Id, Name FROM Assessment__c WHERE Name LIKE 'Foundations - %']) {
    existing.put(a.Name, a);
}
List<Assessment__c> tests = new List<Assessment__c>();
if (!existing.containsKey('Foundations - Core CS')) {
    tests.add(new Assessment__c(Name = 'Foundations - Core CS', Assessment_Category__c = 'Technical Fundamentals',
        Maximum_Marks__c = 10, Passing_Marks__c = 7, Duration_Minutes__c = 15, Is_Active__c = true,
        Assessment_Date__c = Date.today()));
}
if (!existing.containsKey('Foundations - Aptitude')) {
    tests.add(new Assessment__c(Name = 'Foundations - Aptitude', Assessment_Category__c = 'Aptitude',
        Maximum_Marks__c = 10, Passing_Marks__c = 7, Duration_Minutes__c = 15, Is_Active__c = true,
        Assessment_Date__c = Date.today()));
}
if (!existing.containsKey('Foundations - Communication')) {
    tests.add(new Assessment__c(Name = 'Foundations - Communication', Assessment_Category__c = 'Communication',
        Maximum_Marks__c = 10, Passing_Marks__c = 7, Duration_Minutes__c = 15, Is_Active__c = true,
        Assessment_Date__c = Date.today()));
}
insert tests;
Map<String, Id> testIds = new Map<String, Id>();
for (Assessment__c a : tests) {
    testIds.put(a.Name, a.Id);
}
List<Assessment_Question__c> questions = new List<Assessment_Question__c>();
if (testIds.containsKey('Foundations - Core CS')) {
    Id t = testIds.get('Foundations - Core CS');
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 1, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which set of conditions must all hold for a deadlock?',
        Option_A__c = 'Mutual exclusion only', Option_B__c = 'Paging and segmentation',
        Option_C__c = 'Starvation and aging', Option_D__c = 'Mutual exclusion, hold and wait, no preemption, circular wait',
        Correct_Option__c = 'D', Explanation__c = 'These are the four Coffman conditions; breaking any one prevents deadlock.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 2, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which CPU scheduling algorithm can starve long jobs?',
        Option_A__c = 'Round Robin', Option_B__c = 'Shortest Job First',
        Option_C__c = 'First Come First Served', Option_D__c = 'None of them',
        Correct_Option__c = 'B', Explanation__c = 'If short jobs keep arriving, SJF can keep postponing a long job.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 3, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Virtual memory lets a system:',
        Option_A__c = 'Avoid using a disk', Option_B__c = 'Add more CPU cores',
        Option_C__c = 'Run programs larger than the physical memory', Option_D__c = 'Run the CPU faster',
        Correct_Option__c = 'C', Explanation__c = 'Parts of a program are kept on disk and paged into memory when needed.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 4, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which OSI layer is responsible for routing packets between networks?',
        Option_A__c = 'Transport layer', Option_B__c = 'Data link layer',
        Option_C__c = 'Session layer', Option_D__c = 'Network layer',
        Correct_Option__c = 'D', Explanation__c = 'The network layer (layer 3) handles logical addressing and routing, for example with IP.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 5, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'How does TCP differ from UDP?',
        Option_A__c = 'TCP only broadcasts', Option_B__c = 'TCP is connection-oriented and reliable',
        Option_C__c = 'TCP is always faster', Option_D__c = 'TCP is connectionless',
        Correct_Option__c = 'B', Explanation__c = 'TCP sets up a connection and resends lost data; UDP sends without guarantees.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 6, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What is the default port for HTTP?',
        Option_A__c = '80', Option_B__c = '443',
        Option_C__c = '25', Option_D__c = '21',
        Correct_Option__c = 'A', Explanation__c = 'HTTP uses port 80; HTTPS uses 443, FTP 21 and SMTP 25.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 7, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which OOP concept keeps an object\'s data private and exposes it through methods?',
        Option_A__c = 'Recursion', Option_B__c = 'Inheritance',
        Option_C__c = 'Polymorphism', Option_D__c = 'Encapsulation',
        Correct_Option__c = 'D', Explanation__c = 'Encapsulation bundles data with the methods that use it and hides the internal state.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 8, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Method overriding is an example of:',
        Option_A__c = 'Compile-time polymorphism', Option_B__c = 'Method overloading',
        Option_C__c = 'Runtime polymorphism', Option_D__c = 'Encapsulation',
        Correct_Option__c = 'C', Explanation__c = 'The method that runs is chosen at runtime from the object\'s actual class.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 9, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'In Java, a class that cannot be instantiated directly is declared:',
        Option_A__c = 'static', Option_B__c = 'abstract',
        Option_C__c = 'private', Option_D__c = 'final',
        Correct_Option__c = 'B', Explanation__c = 'An abstract class is meant to be extended; you create objects of its subclasses.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 10, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What does DNS do?',
        Option_A__c = 'Translates IP addresses into MAC addresses', Option_B__c = 'Translates domain names into IP addresses',
        Option_C__c = 'Assigns port numbers', Option_D__c = 'Encrypts web traffic',
        Correct_Option__c = 'B', Explanation__c = 'DNS looks up the IP address for a name such as example.com.'));
}
if (testIds.containsKey('Foundations - Aptitude')) {
    Id t = testIds.get('Foundations - Aptitude');
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 1, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What is 15% of 240?',
        Option_A__c = '40', Option_B__c = '36',
        Option_C__c = '38', Option_D__c = '32',
        Correct_Option__c = 'B', Explanation__c = '15% of 240 = 0.15 x 240 = 36.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 2, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'A train covers 180 km in 3 hours. What is its speed in metres per second?',
        Option_A__c = '15 m/s', Option_B__c = '20 m/s',
        Option_C__c = '18 m/s', Option_D__c = '16.67 m/s',
        Correct_Option__c = 'D', Explanation__c = '180 / 3 = 60 km/h, and 60 x 5/18 = 16.67 m/s.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 3, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Find the next number: 2, 6, 12, 20, 30, ?',
        Option_A__c = '40', Option_B__c = '42',
        Option_C__c = '36', Option_D__c = '44',
        Correct_Option__c = 'B', Explanation__c = 'The differences are 4, 6, 8, 10, so the next difference is 12: 30 + 12 = 42.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 4, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'A and B share ₹64 in the ratio 3:5. How much does B get?',
        Option_A__c = '₹24', Option_B__c = '₹30',
        Option_C__c = '₹36', Option_D__c = '₹40',
        Correct_Option__c = 'D', Explanation__c = 'B gets 5/8 of 64 = 40.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 5, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = '6 workers finish a job in 10 days. How many days do 15 workers take?',
        Option_A__c = '5', Option_B__c = '4',
        Option_C__c = '25', Option_D__c = '6',
        Correct_Option__c = 'B', Explanation__c = 'The job is 6 x 10 = 60 worker-days, and 60 / 15 = 4 days.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 6, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What is the simple interest on ₹5,000 at 8% a year for 3 years?',
        Option_A__c = '₹1,000', Option_B__c = '₹1,500',
        Option_C__c = '₹1,200', Option_D__c = '₹1,400',
        Correct_Option__c = 'C', Explanation__c = 'SI = P x R x T / 100 = 5000 x 8 x 3 / 100 = 1200.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 7, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Book is to Author as Painting is to:',
        Option_A__c = 'Colour', Option_B__c = 'Gallery',
        Option_C__c = 'Canvas', Option_D__c = 'Painter',
        Correct_Option__c = 'D', Explanation__c = 'An author creates a book; a painter creates a painting.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 8, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'All coders are engineers. Some engineers are designers. Which follows?',
        Option_A__c = 'It cannot be determined whether any coders are designers', Option_B__c = 'All designers are coders',
        Option_C__c = 'Some coders are designers', Option_D__c = 'No coder is a designer',
        Correct_Option__c = 'A', Explanation__c = 'The designers who are engineers may or may not include any coders, so nothing definite follows.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 9, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What is the angle between the hour and minute hands at 3:00?',
        Option_A__c = '120°', Option_B__c = '45°',
        Option_C__c = '90°', Option_D__c = '60°',
        Correct_Option__c = 'C', Explanation__c = 'Each hour mark is 30°, and the hands are 3 marks apart: 3 x 30 = 90°.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 10, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'A price rises by 20% and then falls by 20%. What is the overall change?',
        Option_A__c = 'A 4% decrease', Option_B__c = 'A 4% increase',
        Option_C__c = 'No change', Option_D__c = 'A 2% decrease',
        Correct_Option__c = 'A', Explanation__c = '100 becomes 120, then 120 x 0.8 = 96, which is 4% less than the start.'));
}
if (testIds.containsKey('Foundations - Communication')) {
    Id t = testIds.get('Foundations - Communication');
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 1, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which sentence is grammatically correct?',
        Option_A__c = 'She doesn\'t likes coffee.', Option_B__c = 'She doesn\'t like coffee.',
        Option_C__c = 'She not like coffee.', Option_D__c = 'She don\'t like coffee.',
        Correct_Option__c = 'B', Explanation__c = 'With she, use does not (doesn\'t) followed by the base verb like.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 2, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Choose the word closest in meaning to \'concise\':',
        Option_A__c = 'Vague', Option_B__c = 'Brief',
        Option_C__c = 'Lengthy', Option_D__c = 'Complicated',
        Correct_Option__c = 'B', Explanation__c = 'Concise means expressing much in few words.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 3, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Choose the word opposite in meaning to \'transparent\':',
        Option_A__c = 'Visible', Option_B__c = 'Clear',
        Option_C__c = 'Obvious', Option_D__c = 'Opaque',
        Correct_Option__c = 'D', Explanation__c = 'Transparent means see-through; opaque means light does not pass through.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 4, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which is the best subject line for an email asking to move your interview?',
        Option_A__c = 'Hi', Option_B__c = 'Interview',
        Option_C__c = 'Request to reschedule my interview on 12 January', Option_D__c = 'Urgent!!!',
        Correct_Option__c = 'C', Explanation__c = 'A clear subject says what you want and which interview it is about.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 5, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'In a group discussion, how should you respond to a point you disagree with?',
        Option_A__c = 'Interrupt straight away', Option_B__c = 'Acknowledge the point, then give your view with a reason',
        Option_C__c = 'Stay silent', Option_D__c = 'Repeat your earlier point more loudly',
        Correct_Option__c = 'B', Explanation__c = 'Acknowledging first shows you listened; a reason makes your view persuasive.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 6, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Fill in the blank: Neither the students nor the teacher ___ present.',
        Option_A__c = 'were', Option_B__c = 'are',
        Option_C__c = 'was', Option_D__c = 'be',
        Correct_Option__c = 'C', Explanation__c = 'With neither ... nor, the verb agrees with the nearer subject, the teacher (singular).'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 7, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which is the most professional way to end a formal email?',
        Option_A__c = 'Bye', Option_B__c = 'Thx',
        Option_C__c = 'Cheers mate', Option_D__c = 'Regards, followed by your full name',
        Correct_Option__c = 'D', Explanation__c = 'A standard closing and your full name keep the email formal and clear.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 8, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'In the STAR method for interview answers, what does A stand for?',
        Option_A__c = 'Attitude', Option_B__c = 'Analysis',
        Option_C__c = 'Action', Option_D__c = 'Answer',
        Correct_Option__c = 'C', Explanation__c = 'STAR is Situation, Task, Action, Result: what you did is the Action.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 9, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which word is spelt correctly?',
        Option_A__c = 'Accommodate', Option_B__c = 'Acommodate',
        Option_C__c = 'Acomodate', Option_D__c = 'Accomodate',
        Correct_Option__c = 'A', Explanation__c = 'Accommodate has a double c and a double m.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 10, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What does active listening mean?',
        Option_A__c = 'Waiting for your turn to speak', Option_B__c = 'Agreeing with everything said',
        Option_C__c = 'Paying full attention and checking you understood, for example by summarising', Option_D__c = 'Taking notes without responding',
        Correct_Option__c = 'C', Explanation__c = 'Active listening is about understanding the speaker and showing it.'));
}
insert questions;
System.debug('SEED tests created: ' + tests.size() + ', questions: ' + questions.size());

// Near-empty tests: hidden from students; results already taken are kept.
List<Assessment__c> retire = [SELECT Id, Name FROM Assessment__c WHERE Is_Active__c = true
    AND Name IN ('Java Programming Assessment', 'DSA', 'Quantitative Aptitude')];
for (Assessment__c a : retire) {
    a.Is_Active__c = false;
}
update retire;
System.debug('SEED tests switched off: ' + retire.size());

// The fifth role: the readiness score and the target-role list already include it.
if ([SELECT COUNT() FROM Job_Role__c WHERE Name = 'Salesforce Developer'] == 0) {
    Job_Role__c sf = new Job_Role__c(Name = 'Salesforce Developer', Is_Active__c = true, Minimum_Readiness_Score__c = 65,
        Role_Description__c = 'Builds apps and automation on the Salesforce platform using Apex, Lightning Web Components and SOQL.');
    sf.put('Interest_Tags__c', 'CRM and Salesforce;Web Development');
    insert sf;
    insert new List<Role_Skill_Requirement__c>{
        new Role_Skill_Requirement__c(Job_Role__c = sf.Id, Required_Skill_Name__c = 'Apex', Skill_Category__c = 'Programming',
            Minimum_Proficiency__c = 65, Is_Mandatory__c = true),
        new Role_Skill_Requirement__c(Job_Role__c = sf.Id, Required_Skill_Name__c = 'SOQL', Skill_Category__c = 'Database',
            Minimum_Proficiency__c = 65, Is_Mandatory__c = true),
        new Role_Skill_Requirement__c(Job_Role__c = sf.Id, Required_Skill_Name__c = 'Lightning Web Components', Skill_Category__c = 'Programming',
            Minimum_Proficiency__c = 60, Is_Mandatory__c = true),
        new Role_Skill_Requirement__c(Job_Role__c = sf.Id, Required_Skill_Name__c = 'JavaScript', Skill_Category__c = 'Programming',
            Minimum_Proficiency__c = 60, Is_Mandatory__c = false),
        new Role_Skill_Requirement__c(Job_Role__c = sf.Id, Required_Skill_Name__c = 'Data Modelling', Skill_Category__c = 'Database',
            Minimum_Proficiency__c = 55, Is_Mandatory__c = false)
    };
    System.debug('SEED role added: Salesforce Developer');
} else {
    System.debug('SEED role already there: Salesforce Developer');
}
