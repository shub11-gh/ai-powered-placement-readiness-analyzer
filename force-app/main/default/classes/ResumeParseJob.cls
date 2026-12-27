/**
 * Sends a resume's text to Gemini outside the page's own transaction (callouts after DML are not
 * allowed). The text has already had personal details removed by ResumeService and is not stored.
 */
public with sharing class ResumeParseJob implements Queueable, Database.AllowsCallouts {

    private final Id studentId;
    private final String cleanedText;

    public ResumeParseJob(Id studentId, String cleanedText) {
        this.studentId = studentId;
        this.cleanedText = cleanedText;
    }

    public void execute(QueueableContext context) {
        ResumeService.parse(studentId, cleanedText);
    }
}
