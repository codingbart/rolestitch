import { reserveClaudeCall } from "./usage.ts";

export async function askClaude(key: string, instructions: string, input: string, schema: object, maxTokens = 8000): Promise<unknown> {
  if (!await reserveClaudeCall()) throw new Error("Claude daily request limit reached");
  const response = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    redirect: "error",
    headers: {
      "content-type": "application/json",
      "anthropic-version": "2023-06-01",
      "x-api-key": key,
    },
    body: JSON.stringify({
      model: process.env.ANTHROPIC_MODEL ?? "claude-haiku-5-5",
      max_tokens: maxTokens,
      system: instructions,
      messages: [{ role: "user", content: input }],
      // Thinking is on by default and shares max_tokens with the answer, so keep it shallow.
      output_config: { effort: "low", format: { type: "json_schema", schema } },
    }),
    signal: AbortSignal.timeout(110_000),
  });
  if (!response.ok) {
    console.error("Claude request failed", response.status, response.headers.get("request-id"));
    throw new Error("Claude unavailable");
  }
  const result = await response.json() as {
    usage?: { input_tokens: number; output_tokens: number };
    stop_reason?: string;
    content?: { type: string; text?: string }[];
  };
  if (result.usage) console.info("Claude tokens", {
    input: result.usage.input_tokens, output: result.usage.output_tokens,
  });
  const text = result.content?.find(block => block.type === "text")?.text;
  if (result.stop_reason !== "end_turn" || !text) throw new Error("Incomplete Claude response");
  return JSON.parse(text);
}
