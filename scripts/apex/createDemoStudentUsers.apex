// Step 1 of 2: creates demo student logins on the free "Salesforce Platform" licences
// for the first students of the demo cohort (as many as there are free licences, at most 6).
// Run:  sf apex run --file scripts/apex/createDemoStudentUsers.apex --target-org PlacementOrg
// No emails are sent. The coordinator opens a student's view with Setup > Users > Login
// (turn on Setup > Login Access Policies > "Administrators Can Log in as Any User" first).
// Re-running is safe: existing demo users are skipped.

List<String> names = new List<String>{ 'Aarav Sharma', 'Diya Nair', 'Rohan Kulkarni', 'Ananya Rao', 'Karthik Iyer', 'Sneha Patil' };
String orgSuffix = UserInfo.getOrganizationId().left(15).toLowerCase();

UserLicense lic = [SELECT TotalLicenses, UsedLicenses FROM UserLicense WHERE Name = 'Salesforce Platform' LIMIT 1];
System.debug(LoggingLevel.WARN, 'Salesforce Platform licences: total ' + lic.TotalLicenses + ', used ' + lic.UsedLicenses);
Integer free = lic.TotalLicenses - lic.UsedLicenses;
Profile platformProfile = [SELECT Id FROM Profile WHERE Name = 'Standard Platform User' LIMIT 1];

Set<String> wanted = new Set<String>();
Map<String, String> usernameByName = new Map<String, String>();
for (String n : names) {
    String u = n.toLowerCase().replace(' ', '.') + '.' + orgSuffix + '@placement.demo';
    usernameByName.put(n, u);
    wanted.add(u);
}
Set<String> existing = new Set<String>();
for (User u : [SELECT Username FROM User WHERE Username IN :wanted]) {
    existing.add(u.Username);
}

List<User> toCreate = new List<User>();
for (String n : names) {
    String username = usernameByName.get(n);
    if (existing.contains(username) || toCreate.size() >= free) {
        continue;
    }
    List<String> parts = n.split(' ');
    toCreate.add(new User(
        FirstName = parts[0], LastName = parts[1],
        Username = username,
        Email = UserInfo.getUserEmail(),
        Alias = (parts[0].left(4) + parts[1].left(4)).toLowerCase(),
        CommunityNickname = username.substringBefore('@').left(40),
        ProfileId = platformProfile.Id,
        TimeZoneSidKey = 'Asia/Kolkata', LocaleSidKey = 'en_IN',
        EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
        // Students don't need Salesforce CRM Content; the org has few of these feature licences.
        UserPermissionsSFContentUser = false
    ));
}
Database.DMLOptions opts = new Database.DMLOptions();
opts.EmailHeader.triggerUserEmail = false;
opts.OptAllOrNone = false;
Integer created = 0;
List<Database.SaveResult> results = Database.insert(toCreate, opts);
for (Integer i = 0; i < results.size(); i++) {
    if (results[i].isSuccess()) {
        created++;
        continue;
    }
    for (Database.Error e : results[i].getErrors()) {
        System.debug(LoggingLevel.WARN, 'NOT CREATED ' + toCreate[i].Username + ': ' + e.getStatusCode() + ' - ' + e.getMessage());
    }
}

Set<Id> userIds = new Set<Id>();
for (User u : [SELECT Id FROM User WHERE Username IN :wanted]) {
    userIds.add(u.Id);
}
List<PermissionSet> sets = [SELECT Id FROM PermissionSet WHERE Name IN ('Placement_Student', 'Gemini_API_Access')];
Set<String> assigned = new Set<String>();
for (PermissionSetAssignment a : [SELECT AssigneeId, PermissionSetId FROM PermissionSetAssignment
                                  WHERE AssigneeId IN :userIds AND PermissionSetId IN :sets]) {
    assigned.add(a.AssigneeId + ':' + a.PermissionSetId);
}
List<PermissionSetAssignment> psa = new List<PermissionSetAssignment>();
for (Id uid : userIds) {
    for (PermissionSet ps : sets) {
        if (!assigned.contains(uid + ':' + ps.Id)) {
            psa.add(new PermissionSetAssignment(AssigneeId = uid, PermissionSetId = ps.Id));
        }
    }
}
insert psa;
System.debug(LoggingLevel.WARN, 'Free Platform licences before: ' + free + '. Users created: ' + created +
    '. Demo student users now: ' + userIds.size() + '. Permission set assignments added: ' + psa.size());
