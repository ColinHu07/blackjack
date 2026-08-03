import http from "node:http";
import { recognizeCards } from "./recognition.mjs";

const port = Number.parseInt(process.env.PORT || "8787", 10);
const apiKey = process.env.GEMINI_API_KEY || "";
const model = process.env.GEMINI_MODEL || "gemini-3.5-flash";
const sharedToken = process.env.BLACKJACK_SHARED_TOKEN || "";
const maxImageBytes = 3 * 1024 * 1024;

const server = http.createServer(async (request, response) => {
  setJsonHeaders(response);

  if (request.method === "GET" && request.url === "/health") {
    return send(response, 200, { ok: true, model, gemini_configured: Boolean(apiKey) });
  }

  if (request.method !== "POST" || request.url !== "/api/recognize") {
    return send(response, 404, { error: "Not found" });
  }
  if (sharedToken && request.headers.authorization !== `Bearer ${sharedToken}`) {
    return send(response, 401, { error: "Unauthorized" });
  }
  if (!String(request.headers["content-type"] || "").startsWith("image/jpeg")) {
    return send(response, 415, { error: "Send a raw JPEG with Content-Type: image/jpeg" });
  }

  try {
    const imageBytes = await readBody(request, maxImageBytes);
    const detection = await recognizeCards({ imageBytes, apiKey, model });
    return send(response, 200, detection);
  } catch (error) {
    const message = error instanceof Error ? error.message : "Recognition failed";
    const status = message === "Request body is too large" ? 413 : 502;
    return send(response, status, { error: message });
  }
});

server.listen(port, "0.0.0.0", () => {
  console.log(`Blackjack recognition server listening on http://0.0.0.0:${port}`);
  console.log(`Model: ${model}; Gemini configured: ${Boolean(apiKey)}`);
});

function readBody(request, limit) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    let tooLarge = false;
    request.on("data", (chunk) => {
      size += chunk.length;
      if (size > limit) {
        tooLarge = true;
        chunks.length = 0;
        return;
      }
      if (!tooLarge) chunks.push(chunk);
    });
    request.on("end", () => {
      if (tooLarge) reject(new Error("Request body is too large"));
      else resolve(new Uint8Array(Buffer.concat(chunks)));
    });
    request.on("error", reject);
  });
}

function setJsonHeaders(response) {
  response.setHeader("content-type", "application/json; charset=utf-8");
  response.setHeader("cache-control", "no-store");
  response.setHeader("x-content-type-options", "nosniff");
}

function send(response, status, body) {
  response.statusCode = status;
  response.end(JSON.stringify(body));
}
