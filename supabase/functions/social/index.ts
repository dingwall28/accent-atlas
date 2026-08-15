import { lessonSequence } from "../_shared/course.ts";
import { errorResponse, HttpError, json, requireText } from "../_shared/http.ts";
import { authenticate, ensureNoError, unwrap } from "../_shared/supabase.ts";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.95.0";

const blockedUsernameFragments = [
  "admin", "support", "moderator", "accentarcade", "fuck", "shit", "bitch", "cunt", "nazi", "racist",
];

Deno.serve(async (request) => {
  if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
  try {
    const { user, admin } = await authenticate(request);
    const body = await request.json() as Record<string, unknown>;
    switch (body.action) {
      case "create_profile": return json(await createProfile(admin, user.id, body));
      case "list_friends": return json({ friends: await listFriends(admin, user.id) });
      case "send_friend_request": await sendFriendRequest(admin, user.id, body); break;
      case "respond_friend_request": await respondFriendRequest(admin, user.id, body); break;
      case "remove_friend": await removeFriend(admin, user.id, body); break;
      case "block_user": await blockUser(admin, user.id, body); break;
      case "report_user": await reportUser(admin, user.id, body); break;
      case "create_challenge": return json(await createChallenge(admin, user.id, body));
      case "list_challenges": return json({ challenges: await listChallenges(admin, user.id) });
      default: throw new HttpError(400, "Unknown social action.");
    }
    return json({ ok: true });
  } catch (error) {
    return errorResponse(error);
  }
});

async function createProfile(admin: SupabaseClient, userID: string, body: Record<string, unknown>) {
  const username = requireText(body.username, "username").toLowerCase();
  const coach = requireText(body.coach, "coach");
  const setting = requireText(body.setting, "setting");
  if (!/^[a-z0-9_]{3,20}$/.test(username) ||
    blockedUsernameFragments.some((fragment) => username.includes(fragment))) {
    throw new HttpError(400, "Choose a different username.");
  }
  if (!["evelyn", "theo"].includes(coach) || !["academy", "pub"].includes(setting)) {
    throw new HttpError(400, "Choose a valid coach and setting.");
  }
  const result = await admin.rpc("server_create_profile", {
    p_user_id: userID, p_username: username, p_coach: coach, p_setting: setting,
  });
  if (result.error) {
    if (result.error.code === "23505" || result.error.message.toLowerCase().includes("username")) {
      throw new HttpError(409, "That username is already in use.");
    }
    throw new HttpError(400, result.error.message);
  }
  return result.data;
}

async function listFriends(admin: SupabaseClient, userID: string) {
  const accepted = unwrap(await admin.from("friendships").select("user_low, user_high")
    .or(`user_low.eq.${userID},user_high.eq.${userID}`));
  const pending = unwrap(await admin.from("friend_requests").select("id, requester_id")
    .eq("addressee_id", userID).eq("status", "pending"));
  const acceptedIDs = accepted.map((row) => row.user_low === userID ? row.user_high : row.user_low);
  const pendingIDs = pending.map((row) => row.requester_id);
  const profileIDs = [...new Set([...acceptedIDs, ...pendingIDs])];
  if (profileIDs.length === 0) return [];
  const profiles = unwrap(await admin.from("profiles").select("id, username, xp, streak, wins")
    .in("id", profileIDs));
  const byID = new Map(profiles.map((profile) => [profile.id, profile]));
  return [
    ...acceptedIDs.flatMap((id) => byID.has(id) ? [{ ...byID.get(id), is_pending: false }] : []),
    ...pending.flatMap((request) => {
      const profile = byID.get(request.requester_id);
      return profile ? [{ ...profile, id: request.id, is_pending: true }] : [];
    }),
  ];
}

async function sendFriendRequest(admin: SupabaseClient, userID: string, body: Record<string, unknown>) {
  const query = requireText(body.query, "username or invite code").replace(/^@/, "");
  const lookup = /^[A-Za-z0-9]{6}$/.test(query)
    ? admin.from("profiles").select("id").eq("invite_code", query.toUpperCase()).maybeSingle()
    : admin.from("profiles").select("id").eq("username", query.toLowerCase()).maybeSingle();
  const profile = unwrap(await lookup);
  if (profile.id === userID) throw new HttpError(400, "You cannot add yourself.");
  await ensureNotBlocked(admin, userID, profile.id);
  const [low, high] = pair(userID, profile.id);
  const friendship = await admin.from("friendships").select("user_low")
    .eq("user_low", low).eq("user_high", high).maybeSingle();
  if (friendship.data) return;
  const result = await admin.from("friend_requests").insert({
    requester_id: userID, addressee_id: profile.id,
  });
  if (result.error && result.error.code !== "23505") throw new HttpError(400, result.error.message);
}

async function respondFriendRequest(admin: SupabaseClient, userID: string, body: Record<string, unknown>) {
  const requestID = requireText(body.requestID, "requestID");
  ensureNoError(await admin.rpc("server_respond_friend_request", {
    p_user_id: userID, p_request_id: requestID, p_accept: body.accept === true,
  }));
}

async function removeFriend(admin: SupabaseClient, userID: string, body: Record<string, unknown>) {
  const friendID = requireText(body.friendID, "friendID");
  const [low, high] = pair(userID, friendID);
  const result = await admin.from("friendships").delete().eq("user_low", low).eq("user_high", high);
  if (result.error) throw new HttpError(400, result.error.message);
}

async function blockUser(admin: SupabaseClient, userID: string, body: Record<string, unknown>) {
  const targetID = requireText(body.targetID, "targetID");
  if (targetID === userID) throw new HttpError(400, "Choose another user.");
  const [low, high] = pair(userID, targetID);
  const blocked = await admin.from("blocks").upsert({ blocker_id: userID, blocked_id: targetID });
  if (blocked.error) throw new HttpError(400, blocked.error.message);
  await Promise.all([
    admin.from("friendships").delete().eq("user_low", low).eq("user_high", high),
    admin.from("friend_requests").delete()
      .or(`and(requester_id.eq.${userID},addressee_id.eq.${targetID}),and(requester_id.eq.${targetID},addressee_id.eq.${userID})`),
    admin.from("challenges").delete()
      .or(`and(challenger_id.eq.${userID},challenged_id.eq.${targetID}),and(challenger_id.eq.${targetID},challenged_id.eq.${userID})`),
  ]);
}

async function reportUser(admin: SupabaseClient, userID: string, body: Record<string, unknown>) {
  const targetID = requireText(body.targetID, "targetID");
  const reason = requireText(body.reason, "reason").slice(0, 500);
  if (targetID === userID) throw new HttpError(400, "Choose another user.");
  const result = await admin.from("username_reports").insert({
    reporter_id: userID, reported_id: targetID, reason,
  });
  if (result.error) throw new HttpError(400, result.error.message);
}

async function createChallenge(admin: SupabaseClient, userID: string, body: Record<string, unknown>) {
  const friendID = requireText(body.friendID, "friendID");
  const packID = requireText(body.packID, "packID");
  const [low, high] = pair(userID, friendID);
  const friendship = await admin.from("friendships").select("user_low")
    .eq("user_low", low).eq("user_high", high).maybeSingle();
  if (!friendship.data) throw new HttpError(403, "Challenges are available only between friends.");
  await ensureNotBlocked(admin, userID, friendID);
  const pack = unwrap(await admin.from("challenge_packs")
    .select("id, accent, phrase_ids, minimum_lesson_order")
    .eq("id", packID).eq("enabled", true).maybeSingle());

  const prerequisiteIndex = Math.max(0, Number(pack.minimum_lesson_order) - 2);
  const prerequisite = lessonSequence[prerequisiteIndex];
  if (prerequisite) {
    const progress = unwrap(await admin.from("lesson_progress").select("user_id, mastered_at")
      .in("user_id", [userID, friendID]).eq("lesson_id", prerequisite));
    if (progress.length !== 2 || progress.some((row) => !row.mastered_at)) {
      throw new HttpError(409, "Both friends must unlock this five-phrase pack first.");
    }
  }

  const challenge = unwrap(await admin.from("challenges").insert({
    pack_id: pack.id,
    accent: pack.accent,
    phrase_ids: pack.phrase_ids,
    challenger_id: userID,
    challenged_id: friendID,
  }).select().single());
  const performance = await admin.from("challenge_performances").insert([
    { challenge_id: challenge.id, user_id: userID },
    { challenge_id: challenge.id, user_id: friendID },
  ]);
  if (performance.error) {
    await admin.from("challenges").delete().eq("id", challenge.id);
    throw new HttpError(400, performance.error.message);
  }
  return serializeChallenge(challenge, await performances(admin, challenge.id), userID);
}

async function listChallenges(admin: SupabaseClient, userID: string) {
  const rows = unwrap(await admin.from("challenges").select()
    .or(`challenger_id.eq.${userID},challenged_id.eq.${userID}`)
    .order("created_at", { ascending: false }).limit(30));
  const result = [];
  for (const challenge of rows) {
    if (challenge.status === "active" && new Date(challenge.expires_at) <= new Date()) {
      ensureNoError(await admin.rpc("server_finalize_challenge", { p_challenge_id: challenge.id }));
      challenge.status = "expired";
    }
    result.push(serializeChallenge(challenge, await performances(admin, challenge.id), userID));
  }
  return result;
}

async function performances(admin: SupabaseClient, challengeID: string) {
  return unwrap(await admin.from("challenge_performances").select()
    .eq("challenge_id", challengeID));
}

function serializeChallenge(challenge: Record<string, unknown>, rows: Array<Record<string, unknown>>, viewerID: string) {
  const revealed = ["completed", "expired"].includes(String(challenge.status));
  return {
    id: challenge.id,
    accent: challenge.accent,
    pack_id: challenge.pack_id,
    phrase_ids: challenge.phrase_ids,
    participant_ids: [challenge.challenger_id, challenge.challenged_id],
    performances: rows.map((performance) => ({
      user_id: performance.user_id,
      best_scores_by_phrase: revealed || performance.user_id === viewerID ? performance.best_scores_by_phrase : {},
      critical_scores_by_phrase: revealed || performance.user_id === viewerID ? performance.critical_scores_by_phrase : {},
      attempt_counts_by_phrase: performance.user_id === viewerID ? performance.attempt_counts_by_phrase : {},
      completed_at: revealed || performance.user_id === viewerID ? performance.completed_at : null,
    })),
    status: challenge.status,
    created_at: challenge.created_at,
    expires_at: challenge.expires_at,
  };
}

async function ensureNotBlocked(admin: SupabaseClient, first: string, second: string) {
  const rows = unwrap(await admin.from("blocks").select("blocker_id")
    .or(`and(blocker_id.eq.${first},blocked_id.eq.${second}),and(blocker_id.eq.${second},blocked_id.eq.${first})`));
  if (rows.length > 0) throw new HttpError(403, "This social action is unavailable.");
}

function pair(first: string, second: string): [string, string] {
  return first < second ? [first, second] : [second, first];
}
