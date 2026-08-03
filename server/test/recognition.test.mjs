import assert from "node:assert/strict";
import test from "node:test";
import { extractOutputText, recognizeCards, validateDetection } from "../src/recognition.mjs";

const validDetection = {
  player_cards: [
    { rank: "A", suit: "SPADES", confidence: 0.98 },
    { rank: "7", suit: "HEARTS", confidence: 0.96 }
  ],
  dealer_up_card: { rank: "9", suit: "DIAMONDS", confidence: 0.94 },
  dealer_visible_cards: [{ rank: "9", suit: "DIAMONDS", confidence: 0.94 }],
  overall_confidence: 0.93,
  warnings: []
};

test("extractOutputText reads the last model output", () => {
  const text = extractOutputText({
    steps: [
      { type: "model_output", content: [{ type: "text", text: "old" }] },
      { type: "thought", content: [] },
      { type: "model_output", content: [{ type: "text", text: "new" }] }
    ]
  });
  assert.equal(text, "new");
});

test("validateDetection accepts and normalizes a card result", () => {
  const result = validateDetection(validDetection);
  assert.equal(result.player_cards[0].rank, "A");
  assert.equal(result.dealer_up_card.rank, "9");
  assert.equal(result.overall_confidence, 0.93);
});

test("validateDetection rejects hallucinated card ranks", () => {
  assert.throws(
    () => validateDetection({ ...validDetection, player_cards: [{ rank: "1", suit: "SPADES", confidence: 1 }] }),
    /rank is invalid/
  );
});

test("recognizeCards sends a private image interaction and validates output", async () => {
  let requestBody;
  const fetchImpl = async (_url, options) => {
    requestBody = JSON.parse(options.body);
    return new Response(JSON.stringify({
      steps: [{ type: "model_output", content: [{ type: "text", text: JSON.stringify(validDetection) }] }]
    }), { status: 200, headers: { "content-type": "application/json" } });
  };

  const result = await recognizeCards({
    imageBytes: new Uint8Array([0xff, 0xd8, 0xff]),
    apiKey: "test-key",
    fetchImpl
  });

  assert.equal(requestBody.model, "gemini-3.5-flash");
  assert.equal(requestBody.store, false);
  assert.equal(requestBody.input[1].type, "image");
  assert.equal(requestBody.response_format.mime_type, "application/json");
  assert.deepEqual(result, validDetection);
});
