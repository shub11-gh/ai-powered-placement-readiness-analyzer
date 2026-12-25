/** Sends an uploaded resume to Gemini outside the upload transaction (callouts after DML are not allowed). */
public with sharing class ResumeParseJob implements Queueable, Database.AllowsCallouts {

    private final Id studentId;
    private final Id contentDocumentId;

    public ResumeParseJob(Id studentId, Id contentDocumentId) {
        this.studentId = studentId;
        this.contentDocumentId = contentDocumentId;
    }

    public void execute(QueueableContext context) {
        ResumeService.parse(studentId, contentDocumentId);
    }
}
