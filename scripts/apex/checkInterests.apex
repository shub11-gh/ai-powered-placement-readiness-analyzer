// Read-only diagnostic: does setup refuse an interest that is not on the list?
System.debug('CHECK listed: ' + SetupWizardController.INTERESTS.contains('Data and Analytics'));
System.debug('CHECK unlisted: ' + SetupWizardController.INTERESTS.contains('Underwater Basket Weaving'));
try {
    SetupWizardController.saveInterests(new List<String>{ 'Underwater Basket Weaving' });
    System.debug('CHECK result: accepted, no error');
} catch (Exception e) {
    System.debug('CHECK result: ' + e.getTypeName() + ' | ' + e.getMessage());
}
