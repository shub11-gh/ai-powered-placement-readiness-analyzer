// CHECK ONLY: lists mentor logins whose surname ends in a number (e.g. "Hegde 6"). Changes nothing.
Set<Id> mentorIds = new Set<Id>();
for (PermissionSetAssignment a : [
    SELECT AssigneeId FROM PermissionSetAssignment WHERE PermissionSet.Name = 'Placement_Mentor'
]) {
    mentorIds.add(a.AssigneeId);
}
Pattern trailingNumber = Pattern.compile('^(.*\\S)\\s+\\d+$');
for (User u : [SELECT Id, FirstName, LastName, Username FROM User WHERE Id IN :mentorIds]) {
    Matcher m = trailingNumber.matcher(u.LastName == null ? '' : u.LastName);
    if (m.matches()) {
        System.debug('WOULD CHANGE ' + u.Username + ': "' + u.LastName + '" -> "' + m.group(1) + '"');
    } else {
        System.debug('ok ' + u.Username + ': "' + u.LastName + '"');
    }
}
