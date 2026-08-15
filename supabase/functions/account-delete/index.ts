import { errorResponse, HttpError, json, requireText } from "../_shared/http.ts";
import { authenticate } from "../_shared/supabase.ts";

Deno.serve(async (request) => {
  if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
  try {
    const { user, admin } = await authenticate(request);
    const body = await request.json() as Record<string, unknown>;
    const authorizationCode = requireText(body.authorizationCode, "Apple authorization code");
    await revokeAppleAuthorization(authorizationCode);

    const { error } = await admin.auth.admin.deleteUser(user.id, false);
    if (error) throw new HttpError(500, "The account could not be deleted.");
    return json({ ok: true });
  } catch (error) {
    return errorResponse(error);
  }
});

async function revokeAppleAuthorization(authorizationCode: string): Promise<void> {
  const clientID = Deno.env.get("APPLE_CLIENT_ID");
  const clientSecret = Deno.env.get("APPLE_CLIENT_SECRET");
  if (!clientID || !clientSecret) {
    throw new HttpError(503, "Apple token revocation is not configured.");
  }
  const body = new URLSearchParams({
    client_id: clientID,
    client_secret: clientSecret,
    token: authorizationCode,
    token_type_hint: "authorization_code",
  });
  const response = await fetch("https://appleid.apple.com/auth/revoke", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body,
  });
  if (!response.ok) throw new HttpError(502, "Apple authorization could not be revoked.");
}
