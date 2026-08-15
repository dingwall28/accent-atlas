import { createClient, type SupabaseClient, type User } from "npm:@supabase/supabase-js@2.95.0";
import { HttpError } from "./http.ts";

export type RequestContext = {
  user: User;
  admin: SupabaseClient;
};

export async function authenticate(request: Request): Promise<RequestContext> {
  const url = Deno.env.get("SUPABASE_URL");
  const publishableKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = request.headers.get("authorization");
  const token = authorization?.replace(/^Bearer\s+/i, "");
  if (!url || !publishableKey || !serviceRoleKey) {
    throw new HttpError(500, "Supabase server secrets are not configured.");
  }
  if (!token) throw new HttpError(401, "Sign in is required.");

  const userClient = createClient(url, publishableKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await userClient.auth.getUser(token);
  if (error || !data.user) throw new HttpError(401, "Your session has expired.");

  return {
    user: data.user,
    admin: createClient(url, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    }),
  };
}

export function unwrap<T>(result: { data: T | null; error: { message: string; code?: string } | null }): T {
  if (result.error) {
    const status = result.error.code === "23505" ? 409 : 400;
    throw new HttpError(status, result.error.message);
  }
  if (result.data === null) throw new HttpError(404, "The requested record was not found.");
  return result.data;
}

export function ensureNoError(result: { error: { message: string; code?: string } | null }): void {
  if (result.error) {
    const status = result.error.code === "23505" ? 409 : 400;
    throw new HttpError(status, result.error.message);
  }
}
