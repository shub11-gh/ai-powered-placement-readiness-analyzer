/**
 * Thin client for the Gemini Interactions API (POST /v1beta/interactions)
 * through the Gemini_API Named Credential. The API key lives in the
 * Named / External Credential, never in code.
 */
public with sharing class GeminiService {

    @TestVisible private static final String PRIMARY_MODEL = 'gemini-3.8-flash';
    @TestVisible private static final String BACKUP_MODEL = 'gemini-3.5-flash-lite';

    // An 8-week roadmap plus recommendations needs far more than 512 tokens;
    // with 512 the reply was cut off before the roadmap section.
    private static final Integer MAX_OUTPUT_TOKENS = 4096;

    public static String generateText(String prompt) {

        if (String.isBlank(prompt)) {
            throw new CalloutException('Prompt cannot be empty.');
        }
        return call(prompt);
    }

    /**
     * Sends a PDF (base64) together with an instruction, using the Interactions API
     * "document" input. Used for resume analysis.
     */
    public static String generateFromDocument(String prompt, String base64Pdf) {
        if (String.isBlank(prompt) || String.isBlank(base64Pdf)) {
            throw new CalloutException('Prompt and document are required.');
        }
        return call(new List<Object>{
            new Map<String, Object>{ 'type' => 'text', 'text' => prompt },
            new Map<String, Object>{ 'type' => 'document', 'data' => base64Pdf, 'mime_type' => 'application/pdf' }
        });
    }

    private static String call(Object input) {

        HttpResponse response = sendRequest(PRIMARY_MODEL, input);

        // 429 (rate limit) and 5xx (busy) are worth one try on the lighter model.
        Integer status = response.getStatusCode();
        if (status == 429 || status >= 500) {
            response = sendRequest(BACKUP_MODEL, input);
        }

        if (response.getStatusCode() != 200) {
            throw new CalloutException(
                'AI service error HTTP ' + response.getStatusCode() + ': ' +
                response.getBody().left(500)
            );
        }

        String text = extractText(response.getBody());

        if (String.isBlank(text)) {
            throw new CalloutException('The AI returned no text. Please try again.');
        }

        return text;
    }

    /**
     * Pulls the model's text out of an Interactions API response. Reads the
     * "steps" shape (type = model_output) and, as a fallback, "outputs".
     */
    @TestVisible
    private static String extractText(String body) {

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(body);

        List<String> generatedText = new List<String>();

        List<Object> steps = (List<Object>) result.get('steps');
        if (steps != null) {
            for (Object stepObject : steps) {
                Map<String, Object> step = (Map<String, Object>) stepObject;
                if ((String) step.get('type') == 'model_output') {
                    addTextParts((List<Object>) step.get('content'), generatedText);
                }
            }
        }

        if (generatedText.isEmpty()) {
            addTextParts((List<Object>) result.get('outputs'), generatedText);
        }

        return String.join(generatedText, '\n');
    }

    private static void addTextParts(List<Object> parts, List<String> sink) {
        if (parts == null) {
            return;
        }
        for (Object partObject : parts) {
            Map<String, Object> part = (Map<String, Object>) partObject;
            if (part.get('text') != null) {
                sink.add((String) part.get('text'));
            }
        }
    }

    private static HttpResponse sendRequest(String modelName, Object input) {

        HttpRequest request = new HttpRequest();
        request.setEndpoint('callout:Gemini_API/v1beta/interactions');
        request.setMethod('POST');
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setTimeout(110000);

        Map<String, Object> payload = new Map<String, Object>{
            'model' => modelName,
            'input' => input,
            'generation_config' => new Map<String, Object>{
                'thinking_level' => 'low',
                'max_output_tokens' => MAX_OUTPUT_TOKENS
            }
        };

        request.setBody(JSON.serialize(payload));

        try {
            return new Http().send(request);
        } catch (Exception e) {
            throw new CalloutException('Could not reach the AI service: ' + e.getMessage());
        }
    }
}
