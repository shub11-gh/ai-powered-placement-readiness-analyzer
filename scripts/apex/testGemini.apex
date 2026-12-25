Schema.DescribeSObjectResult objInfo =
    AI_Analysis__c.SObjectType.getDescribe();

Schema.DescribeFieldResult statusInfo =
    AI_Analysis__c.Analysis_Status__c.getDescribe();

Schema.DescribeFieldResult errorInfo =
    AI_Analysis__c.Error_Details__c.getDescribe();

Schema.DescribeFieldResult recommendationsInfo =
    AI_Analysis__c.Personalised_Recommendations__c.getDescribe();

Schema.DescribeFieldResult roadmapInfo =
    AI_Analysis__c.Learning_Roadmap__c.getDescribe();

Schema.DescribeFieldResult providerInfo =
    AI_Analysis__c.AI_Provider__c.getDescribe();

System.debug('OBJECT UPDATE: ' + objInfo.isUpdateable());
System.debug('STATUS UPDATE: ' + statusInfo.isUpdateable());
System.debug('ERROR UPDATE: ' + errorInfo.isUpdateable());
System.debug('RECOMMENDATIONS UPDATE: ' + recommendationsInfo.isUpdateable());
System.debug('ROADMAP UPDATE: ' + roadmapInfo.isUpdateable());
System.debug('PROVIDER UPDATE: ' + providerInfo.isUpdateable());