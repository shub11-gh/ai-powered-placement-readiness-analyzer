@IsTest
private class PersonNamesTest {

    @IsTest
    static void namesComeFromFirstAndLastName() {
        User me = [SELECT Id, FirstName, LastName FROM User WHERE Id = :UserInfo.getUserId()];
        String expected = ((me.FirstName == null ? '' : me.FirstName) + ' ' + me.LastName).trim();

        Assert.areEqual(expected, PersonNames.of(me.Id));
        Assert.areEqual(expected, PersonNames.of(new Set<Id>{ me.Id, null }).get(me.Id));
        Assert.isNull(PersonNames.of((Id) null));
        Assert.isTrue(PersonNames.of((Set<Id>) null).isEmpty());
        Assert.isTrue(PersonNames.of(new Set<Id>()).isEmpty());
    }
}
