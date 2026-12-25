@IsTest
private class PortalLoginControllerTest {

    @IsTest
    static void usernamesPassThroughAndUniqueEmailsBecomeUsernames() {
        User me = [SELECT Username, Email FROM User WHERE Id = :UserInfo.getUserId()];
        Assert.areEqual('plainname', PortalLoginController.resolveUsername('plainname'));
        Assert.areEqual(me.Username, PortalLoginController.resolveUsername(me.Username));
        Assert.areEqual('nobody@example.invalid', PortalLoginController.resolveUsername('nobody@example.invalid'),
            'An unknown email is passed on unchanged, so the failure looks the same as a wrong password');

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String stamp = String.valueOf(Datetime.now().getTime());
        User u = new User(Username = 'login.test.' + stamp + '@example.invalid', Email = 'unique.' + stamp + '@example.invalid',
            LastName = 'Login', Alias = 'logint', TimeZoneSidKey = 'Asia/Kolkata', LocaleSidKey = 'en_IN',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US', ProfileId = p.Id);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert u;
        }
        Assert.areEqual(u.Username, PortalLoginController.resolveUsername(u.Email), 'One user with this email');
    }

    @IsTest
    static void sharedEmailsAreNotGuessed() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String stamp = String.valueOf(Datetime.now().getTime());
        String shared = 'shared.' + stamp + '@example.invalid';
        List<User> users = new List<User>();
        for (Integer i = 0; i < 2; i++) {
            users.add(new User(Username = 'shared' + i + '.' + stamp + '@example.invalid', Email = shared,
                LastName = 'Shared' + i, Alias = 'shr' + i, TimeZoneSidKey = 'Asia/Kolkata', LocaleSidKey = 'en_IN',
                EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US', ProfileId = p.Id));
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert users;
        }
        Assert.areEqual(shared, PortalLoginController.resolveUsername(shared));
    }

    @IsTest
    static void onlyPathsInsideTheSiteAreFollowed() {
        Assert.areEqual('/s/', PortalLoginController.safeStartUrl(' /s/ '));
        Assert.isNull(PortalLoginController.safeStartUrl('https://evil.example.com'));
        Assert.isNull(PortalLoginController.safeStartUrl('//evil.example.com'));
        Assert.isNull(PortalLoginController.safeStartUrl('/\\evil.example.com'));
        Assert.isNull(PortalLoginController.safeStartUrl(null));
    }

    @IsTest
    static void missingDetailsAndWrongPasswordsGetAClearMessage() {
        Boolean blankRefused = false;
        try {
            PortalLoginController.login('', 'x', null);
        } catch (Exception e) {
            blankRefused = true;
        }
        Assert.isTrue(blankRefused, 'Blank username is refused');

        Boolean wrongRefused = false;
        try {
            PortalLoginController.login('nobody@example.invalid', 'wrong-password', '/s/');
        } catch (Exception e) {
            wrongRefused = true;
        }
        Assert.isTrue(wrongRefused, 'A failed sign-in is reported, never treated as success');
    }

    @IsTest
    static void passwordResetNeverRevealsWhetherAnAccountExists() {
        Boolean blankRefused = false;
        try {
            PortalLoginController.forgotPassword('  ');
        } catch (Exception e) {
            blankRefused = true;
        }
        Assert.isTrue(blankRefused, 'A blank username is refused');

        // An unknown account ends quietly, exactly like a known one.
        PortalLoginController.forgotPassword('nobody@example.invalid');
        PortalLoginController.forgotPassword(UserInfo.getUserName());
        Assert.isTrue(true, 'No exception for known or unknown accounts');
    }

    @IsTest
    static void failuresExplainWhatToDo() {
        Assert.areEqual(PortalLoginController.FAILED, PortalLoginController.failureMessage('nobody.' + Datetime.now().getTime() + '@example.invalid'),
            'An unknown username looks the same as a wrong password');
        Assert.areEqual(PortalLoginController.FAILED, PortalLoginController.failureMessage(UserInfo.getUserName()),
            'An active, unlocked account gets the wrong-password message');

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String stamp = String.valueOf(Datetime.now().getTime());
        User off = new User(Username = 'inactive.' + stamp + '@example.invalid', Email = 'inactive.' + stamp + '@example.invalid',
            LastName = 'Inactive', Alias = 'inact', TimeZoneSidKey = 'Asia/Kolkata', LocaleSidKey = 'en_IN',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US', ProfileId = p.Id, IsActive = false);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert off;
        }
        Assert.areEqual(PortalLoginController.INACTIVE, PortalLoginController.failureMessage(off.Username));
    }
}
