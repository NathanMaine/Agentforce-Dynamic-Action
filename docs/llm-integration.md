# LLM Integration Guide

Agentforce Dynamic Action ships with a stubbed LLM client (`LLMClientGateway.StubLLMClient`) so you can run locally without network calls. To connect a real provider, implement the `LLMClientGateway.LLMClient` interface.

## Use your own AI server

`OpenAIClient.cls` speaks the OpenAI Chat Completions API, so it works with Ollama, LM Studio, vLLM and OpenAI itself.

### What Salesforce needs

Apex callouts leave from Salesforce's cloud. **Salesforce cannot reach a server on your home or office network**, so `localhost` and private addresses such as `192.168.x.x` do not work. To use your own model you have to publish it:

1. A **public HTTPS address** with a certificate from a publicly trusted authority, through a reverse proxy or a tunnel.
2. **Authentication in front of it.** Model servers have none of their own, and a public address without it lets anyone use your machine. Set the matching authentication on the Named Credential in Setup.
3. For Ollama behind a proxy or tunnel, have it send the header `Host: localhost:11434`. Ollama answers 403 to an unfamiliar host name; its FAQ shows the option for common tunnels.

Prompts include your org's schema and your goal text. They travel from Salesforce to the address you configure, so this is not an air-gapped setup.

These steps were not tested against a live org.

### Configure

1. **Deploy, then set the endpoint.** In Setup, open Named Credentials, `LLM_Provider`, and replace `https://your-llm-server.example.com` with your server's public address, without `/v1` (the client adds `/v1/chat/completions`). Redeploying this repo restores the placeholder, so change it in `force-app/main/default/namedCredentials/LLM_Provider.namedCredential-meta.xml` as well if you want it to stick.

2. **Set the model** in `scripts/register-llm.apex` (default `llama3.1:8b`).

3. **Register and call in the same script.** A registration lasts for one Apex transaction, so running `register-llm.apex` on its own does not affect a later run:
   ```bash
   mkdir -p .tmp
   cat scripts/register-llm.apex scripts/recommend.apex > .tmp/recommend-llm.apex
   sf apex run -o dynamicAction -f .tmp/recommend-llm.apex
   ```

Apex allows 120 seconds for a callout at most, so choose a model and hardware that answer within that.

Local models often wrap the JSON in prose or a code fence; the ranker takes the array out of the reply. If there is no usable array it logs an error and keeps the heuristic ranking.

### OpenAI instead

This sends your prompts to OpenAI and happens only if you set it up: point the Named Credential at `https://api.openai.com`, give it your API key as an `Authorization` header, and use an OpenAI model name such as `gpt-4o-mini` in `register-llm.apex`.

## OpenAI Client Implementation

The included `OpenAIClient.cls` implements the interface using OpenAI's Chat Completions API:

```apex
public with sharing class OpenAIClient implements LLMClientGateway.LLMClient {
    private String model;
    
    public OpenAIClient(String modelName) { 
        this.model = modelName; 
    }

    public String complete(LLMClientGateway.LLMRequest request) {
        // Uses callout:LLM_Provider Named Credential
        // Formats request as Chat Completions API
        // Returns parsed response content
    }
}
```

**Models**: any model your server offers. The name passed to the constructor is the one sent.

**Azure OpenAI**: Update the Named Credential endpoint to your Azure resource and adjust the API path accordingly.

## Interface

```apex
public interface LLMClient {
    String complete(LLMClientGateway.LLMRequest request);
}
```

Each request contains:
- `prompt` – Fully rendered prompt string produced by `PromptLibrary`.
- `model` – Recorded on the request. `OpenAIClient` sends the name passed to its constructor, not this field.
- `temperature` / `maxTokens` – Tunable generation parameters.
- `metadata` – Map containing the original goal and optional schema slice for logging/telemetry.

## Implementation Steps

1. **Create a service class** implementing `LLMClient`. Example skeleton:
   ```apex
   public with sharing class VertexLLMClient implements LLMClientGateway.LLMClient {
       public String complete(LLMClientGateway.LLMRequest request) {
           // Callout to external LLM endpoint
           HttpRequest http = new HttpRequest();
           http.setMethod('POST');
           http.setEndpoint('callout:VertexAI');
           http.setBody(JSON.serialize(new Map<String, Object>{
               'model' => request.model,
               'prompt' => request.prompt,
               'temperature' => request.temperature,
               'maxOutputTokens' => request.maxTokens
           }));
           HttpResponse res = new Http().send(http);
           return res.getBody();
       }
   }
   ```

2. **Register the client** during org setup (e.g., custom metadata, setup script, or initialization block):
   ```apex
   LLMClientGateway.register(new VertexLLMClient());
   ```

3. **Normalize response JSON** to match the blueprint contract. If the provider returns text, ensure the string contains strictly JSON as described in `docs/blueprint-contract.md`. Consider adding:
   - JSON sanitization (strip markdown, code fences)
   - Retry logic for malformed responses
   - Telemetry logging of prompts/responses

## Prompt Customization

`PromptLibrary.blueprintPrompt` is the single source of truth for the blueprint request. Customize it to include:
- Schema annotations (field descriptions, picklist values)
- Compliance policies (fields requiring encryption)
- Example blueprints showing desired output shape

Version prompts in metadata or custom settings so experimentation doesn’t require code changes.

## Telemetry & Monitoring

Track prompt/response pairs to a custom object for observability:
- Goal, schema slice digest, model ID
- LLM latency, token counts, cost (if available)
- Post-generation validation results (parse success, guardrail failures)

Telemetry helps build feedback loops to improve prompt engineering and identify hallucinations early.

## Named Credential Quick Start

1. Deploy `namedCredentials/LLM_Provider.namedCredential-meta.xml`.
2. Update the endpoint/credential on the Named Credential in Setup.
3. Implement an `LLMClientGateway.LLMClient` that issues callouts via the Named Credential:
   ```apex
   HttpRequest req = new HttpRequest();
   req.setEndpoint('callout:LLM_Provider');
   req.setMethod('POST');
   // add body / headers
   ```
