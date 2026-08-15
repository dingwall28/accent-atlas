export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

export function errorResponse(error: unknown): Response {
  const message = error instanceof Error ? error.message : "Unexpected server error.";
  const status = error instanceof HttpError ? error.status : 500;
  if (status >= 500) console.error(error);
  return json({ error: message }, status);
}

export class HttpError extends Error {
  constructor(public readonly status: number, message: string) {
    super(message);
  }
}

export function requireText(value: unknown, label: string): string {
  const text = String(value ?? "").trim();
  if (!text) throw new HttpError(400, `${label} is required.`);
  return text;
}
