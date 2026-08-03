const RANKS = new Set(["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]);
const SUITS = new Set(["CLUBS", "DIAMONDS", "HEARTS", "SPADES", "UNKNOWN"]);

const cardSchema = {
  type: "object",
  additionalProperties: false,
  properties: {
    rank: { type: "string", enum: [...RANKS] },
    suit: { type: "string", enum: [...SUITS] },
    confidence: { type: "number", minimum: 0, maximum: 1 }
  },
  required: ["rank", "suit", "confidence"]
};

export const recognitionSchema = {
  type: "object",
  additionalProperties: false,
  properties: {
    player_cards: {
      type: "array",
      minItems: 0,
      maxItems: 12,
      items: cardSchema,
      description: "Face-up cards in the wearer's active player hand only."
    },
    dealer_up_card: {
      ...cardSchema,
      type: ["object", "null"],
      description: "The dealer upcard. Never infer a face-down hole card."
    },
    dealer_visible_cards: {
      type: "array",
      minItems: 0,
      maxItems: 12,
      items: cardSchema
    },
    overall_confidence: { type: "number", minimum: 0, maximum: 1 },
    warnings: { type: "array", maxItems: 6, items: { type: "string" } }
  },
  required: [
    "player_cards",
    "dealer_up_card",
    "dealer_visible_cards",
    "overall_confidence",
    "warnings"
  ]
};

const prompt = `You are a conservative playing-card vision parser for a consented blackjack practice table.

Analyze only cards that are clearly visible and face-up in this first-person camera frame.
- The wearer's player hand is normally the closest hand near the bottom/center of the frame.
- The dealer row is normally farther away near the top/center.
- If multiple player betting spots are visible, use only the spot centered in front of the camera.
- dealer_up_card is the dealer's original exposed card, not a later hit card.
- Never infer, guess, or report a face-down dealer hole card.
- Do not treat printed table graphics, chips, phones, or card-like objects as cards.
- Use UNKNOWN for suit only when rank is clear but suit is not.
- Return empty player_cards or null dealer_up_card when placement or rank is uncertain.
- Warnings should briefly explain ambiguity. Do not give blackjack strategy.`;

export async function recognizeCards({ imageBytes, apiKey, model = "gemini-3.5-flash", fetchImpl = fetch }) {
  if (!apiKey) throw new Error("GEMINI_API_KEY is not configured");
  if (!(imageBytes instanceof Uint8Array) || imageBytes.length === 0) {
    throw new Error("A non-empty JPEG image is required");
  }

  const response = await fetchImpl(
    "https://generativelanguage.googleapis.com/v1beta/interactions",
    {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-goog-api-key": apiKey,
        "api-revision": "2026-05-20"
      },
      body: JSON.stringify({
        model,
        store: false,
        input: [
          { type: "text", text: prompt },
          {
            type: "image",
            data: Buffer.from(imageBytes).toString("base64"),
            mime_type: "image/jpeg"
          }
        ],
        response_format: {
          type: "text",
          mime_type: "application/json",
          schema: recognitionSchema
        },
        generation_config: { thinking_level: "low", temperature: 0 }
      }),
      signal: AbortSignal.timeout(30_000)
    }
  );

  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    const detail = body?.error?.message || `Gemini request failed (${response.status})`;
    throw new Error(detail);
  }

  const outputText = extractOutputText(body);
  let parsed;
  try {
    parsed = JSON.parse(outputText);
  } catch {
    throw new Error("Gemini returned malformed structured output");
  }
  return validateDetection(parsed);
}

export function extractOutputText(interaction) {
  const steps = Array.isArray(interaction?.steps) ? interaction.steps : [];
  for (let index = steps.length - 1; index >= 0; index -= 1) {
    const step = steps[index];
    if (step?.type !== "model_output" || !Array.isArray(step.content)) continue;
    const text = step.content
      .filter((part) => part?.type === "text" && typeof part.text === "string")
      .map((part) => part.text)
      .join("");
    if (text) return text;
  }
  throw new Error("Gemini response did not contain text output");
}

export function validateDetection(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new Error("Detection must be an object");
  }
  const playerCards = validateCards(value.player_cards, "player_cards");
  const dealerVisibleCards = validateCards(value.dealer_visible_cards, "dealer_visible_cards");
  const dealerUpCard = value.dealer_up_card == null
    ? null
    : validateCard(value.dealer_up_card, "dealer_up_card");
  const overallConfidence = finiteConfidence(value.overall_confidence, "overall_confidence");
  const warnings = Array.isArray(value.warnings)
    ? value.warnings.slice(0, 6).map((warning) => String(warning).slice(0, 240))
    : [];

  return {
    player_cards: playerCards,
    dealer_up_card: dealerUpCard,
    dealer_visible_cards: dealerVisibleCards,
    overall_confidence: overallConfidence,
    warnings
  };
}

function validateCards(value, field) {
  if (!Array.isArray(value) || value.length > 12) throw new Error(`${field} is invalid`);
  return value.map((card, index) => validateCard(card, `${field}[${index}]`));
}

function validateCard(value, field) {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new Error(`${field} is invalid`);
  }
  const rank = String(value.rank || "").toUpperCase();
  const suit = String(value.suit || "").toUpperCase();
  if (!RANKS.has(rank)) throw new Error(`${field}.rank is invalid`);
  if (!SUITS.has(suit)) throw new Error(`${field}.suit is invalid`);
  return { rank, suit, confidence: finiteConfidence(value.confidence, `${field}.confidence`) };
}

function finiteConfidence(value, field) {
  const number = Number(value);
  if (!Number.isFinite(number) || number < 0 || number > 1) {
    throw new Error(`${field} is invalid`);
  }
  return number;
}
