// APPLY: removes a trailing number from mentor surnames ("Hegde 6" -> "Hegde"). Run the -check script first.
Set<Id> mentorIds = new Set<Id>();
for (PermissionSetAssignment a : [
    SELECT AssigneeId FROM PermissionSetAssignment WHERE PermissionSet.Name = 'Placement_Mentor'
]) {
    mentorIds.add(a.AssigneeId);
}
Pattern trailingNumber = Pattern.compile('^(.*\\S)\\s+\\d+$');
List<User> changes = new List<User>();
for (User u : [SELECT Id, LastName, Username FROM User WHERE Id IN :mentorIds]) {
    Matcher m = trailingNumber.matcher(u.LastName == null ? '' : u.LastName);
    if (m.matches()) {
        changes.add(new User(Id = u.Id, LastName = m.group(1)));
        System.debug('CHANGED ' + u.Username + ': "' + u.LastName + '" -> "' + m.group(1) + '"');
    }
}
update changes;
System.debug(changes.size() + ' surname(s) fixed.');
