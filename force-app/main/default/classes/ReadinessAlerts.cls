/**
 * Email alerts (Task-1 FR-22):
 *  - At Risk: when a recalculation moves a student into the At Risk band, the student
 *    and their mentor are emailed straight away.
 *  - Overdue actions: OverdueActionDigest (scheduled daily) emails each student with
 *    overdue plan items, and each mentor one summary of their mentees.
 * Sending never blocks scoring: failures (e.g. org email deliverability off) are swallowed.
 */
public without sharing class ReadinessAlerts {

    public static final String AT_RISK = 'At Risk';

    /**
     * Admin data scripts (clean-ups, imports) set this to true first. Deleting or loading a
     * student's records step by step moves the score through several bands, which would
     * otherwise send an At Risk email about a change that is not real.
     */
    public static Boolean muted = false;

    public static void notifyAtRisk(Set<Id> studentIds) {
        if (muted) {
            return;
        }
        send(buildAtRiskEmails(studentIds));
    }

    @TestVisible
    private static List<Messaging.SingleEmailMessage> buildAtRiskEmails(Set<Id> studentIds) {
        List<Messaging.SingleEmailMessage> out = new List<Messaging.SingleEmailMessage>();
        if (studentIds == null || studentIds.isEmpty()) {
            return out;
        }
        for (Student_Profile__c s : [
            SELECT Id, Name, Readiness_Score__c, Readiness_Role__c, Student_User__c, Mentor__c
            FROM Student_Profile__c WHERE Id IN :studentIds
        ]) {
            String body =
                'The placement readiness score for ' + s.Name + ' is now ' + s.Readiness_Score__c +
                ' for the ' + s.Readiness_Role__c + ' role, which is in the At Risk band.\n\n' +
                'Open Placement Readiness to see the biggest gaps and the 4-week action plan. ' +
                'A mentor conversation this week is recommended.';
            if (s.Student_User__c != null) {
                out.add(message(s.Student_User__c, 'Your placement readiness needs attention', body));
            }
            if (s.Mentor__c != null) {
                out.add(message(s.Mentor__c, 'Mentee at risk: ' + s.Name, body));
            }
        }
        return out;
    }

    /** One email per student with overdue items, and one summary per mentor. */
    @TestVisible
    public static List<Messaging.SingleEmailMessage> buildOverdueEmails() {
        List<Messaging.SingleEmailMessage> out = new List<Messaging.SingleEmailMessage>();
        Map<Id, List<String>> itemsByStudent = new Map<Id, List<String>>();
        for (Action_Item__c a : [
            SELECT Student_Profile__c, Name, Due_Date__c FROM Action_Item__c
            WHERE Due_Date__c < TODAY AND Status__c != 'Completed'
            ORDER BY Due_Date__c LIMIT 2000
        ]) {
            if (!itemsByStudent.containsKey(a.Student_Profile__c)) {
                itemsByStudent.put(a.Student_Profile__c, new List<String>());
            }
            itemsByStudent.get(a.Student_Profile__c).add('- ' + a.Name + ' (due ' + a.Due_Date__c.format() + ')');
        }
        if (itemsByStudent.isEmpty()) {
            return out;
        }
        Map<Id, List<String>> linesByMentor = new Map<Id, List<String>>();
        for (Student_Profile__c s : [
            SELECT Id, Name, Student_User__c, Mentor__c FROM Student_Profile__c WHERE Id IN :itemsByStudent.keySet()
        ]) {
            List<String> items = itemsByStudent.get(s.Id);
            if (s.Student_User__c != null) {
                out.add(message(s.Student_User__c, 'You have ' + items.size() + ' overdue placement actions',
                    'These actions in your plan are past their due date:\n' + String.join(items, '\n') +
                    '\n\nOpen Action plan in Placement Readiness to update them, or refresh the plan for new tasks.'));
            }
            if (s.Mentor__c != null) {
                if (!linesByMentor.containsKey(s.Mentor__c)) {
                    linesByMentor.put(s.Mentor__c, new List<String>());
                }
                linesByMentor.get(s.Mentor__c).add(s.Name + ': ' + items.size() + ' overdue');
            }
        }
        for (Id mentorId : linesByMentor.keySet()) {
            out.add(message(mentorId, 'Mentees with overdue placement actions',
                String.join(linesByMentor.get(mentorId), '\n') + '\n\nOpen Placement Readiness for details.'));
        }
        return out;
    }

    public static void send(List<Messaging.SingleEmailMessage> emails) {
        if (emails.isEmpty() || Limits.getEmailInvocations() >= Limits.getLimitEmailInvocations()) {
            return;
        }
        try {
            Messaging.sendEmail(emails, false);
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Readiness alert not sent: ' + e.getMessage());
        }
    }

    private static Messaging.SingleEmailMessage message(Id userId, String subject, String body) {
        Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
        m.setTargetObjectId(userId);
        m.setSaveAsActivity(false);
        m.setSubject(subject);
        m.setPlainTextBody(body + '\n\n-- Placement Readiness');
        return m;
    }
}
