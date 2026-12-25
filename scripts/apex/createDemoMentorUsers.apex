// Step 1 of 2: creates two demo mentor logins on the free full "Salesforce" licences.
// Run:  sf apex run --file scripts/apex/createDemoMentorUsers.apex --target-org PlacementOrg
// No emails are sent; open a mentor's view with Setup > Users > Login. Safe to re-run.

List<String> names = new List<String>{ 'Kavya Hegde', 'Rahul Verma' };
String orgSuffix = UserInfo.getOrganizationId().left(15).toLowerCase();

UserLicense lic = [SELECT TotalLicenses, UsedLicenses FROM UserLicense WHERE Name = 'Salesforce' LIMIT 1];
Integer free = lic.TotalLicenses - lic.UsedLicenses;
System.debug(LoggingLevel.WARN, 'Salesforce licences: total ' + lic.TotalLicenses + ', used ' + lic.UsedLicenses);
Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

Set<String> wanted = new Set<String>();
for (String n : names) {
    wanted.add(n.toLowerCase().replace(' ', '.') + '.mentor.' + orgSuffix + '@placement.demo');
}
Set<String> existing = new Set<String>();
for (User u : [SELECT Username FROM User WHERE Username IN :wanted]) {
    existing.add(u.Username);
}
List<User> toCreate = new List<User>();
for (String n : names) {
    String username = n.toLowerCase().replace(' ', '.') + '.mentor.' + orgSuffix + '@placement.demo';
    if (existing.contains(username) || toCreate.size() >= free) {
        continue;
    }
    List<String> parts = n.split(' ');
    toCreate.add(new User(
        FirstName = parts[0], LastName = parts[1], Title = 'Faculty Mentor',
        Username = username, Email = UserInfo.getUserEmail(),
        Alias = ('m' + parts[0].left(3) + parts[1].left(3)).toLowerCase(),
        CommunityNickname = username.substringBefore('@').left(40),
        ProfileId = standardProfile.Id,
        TimeZoneSidKey = 'Asia/Kolkata', LocaleSidKey = 'en_IN',
        EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
        UserPermissionsSFContentUser = false
    ));
}
Database.DMLOptions opts = new Database.DMLOptions();
opts.EmailHeader.triggerUserEmail = false;
opts.OptAllOrNone = false;
Integer created = 0;
List<Database.SaveResult> results = Database.insert(toCreate, opts);
for (Integer i = 0; i < results.size(); i++) {
    if (results[i].isSuccess()) { created++; continue; }
    for (Database.Error e : results[i].getErrors()) {
        System.debug(LoggingLevel.WARN, 'NOT CREATED ' + toCreate[i].Username + ': ' + e.getStatusCode() + ' - ' + e.getMessage());
    }
}

Set<Id> userIds = new Map<Id, User>([SELECT Id FROM User WHERE Username IN :wanted]).keySet();
List<PermissionSet> sets = [SELECT Id FROM PermissionSet WHERE Name IN ('Placement_Mentor', 'Gemini_API_Access')];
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
System.debug(LoggingLevel.WARN, 'Mentors created: ' + created + '. Mentor users now: ' + userIds.size() +
    '. Permission set assignments added: ' + psa.size());
