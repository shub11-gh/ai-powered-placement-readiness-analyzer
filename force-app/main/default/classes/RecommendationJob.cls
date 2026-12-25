/**
 * Runs the Gemini call in its own transaction, after the analysis record
 * has been saved. Enqueued by SkillGapAnalysisController.analyzeStudent.
 */
public with sharing class RecommendationJob implements Queueable, Database.AllowsCallouts {

    private final Id analysisId;

    public RecommendationJob(Id analysisId) {
        this.analysisId = analysisId;
    }

    public void execute(QueueableContext context) {
        PlacementRecommendationService.generateRecommendations(analysisId);
    }
}
