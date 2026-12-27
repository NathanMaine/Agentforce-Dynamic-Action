// The model name as your server lists it. The server address is the LLM_Provider
// Named Credential. Registration lasts for this transaction only.
LLMClientGateway.register(new OpenAIClient('llama3.1:8b'));
System.debug('Registered OpenAIClient for LLMClientGateway.');
