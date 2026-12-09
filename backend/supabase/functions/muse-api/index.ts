// Guide Backend API: /muse-api (Supabase Edge Function)
// 設計書 §5.7（Muse AI 連携用 Backend API）準拠
//
// - MCP サーバーから DB へ直接アクセスさせず、必ずこの Backend API を経由する
// - ユーザー JWT + RLS でデータを分離し、全操作を audit_logs へ記録する
// - 書き込み操作は confirmed: true（ユーザー確認済み）を必須とする

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

interface MuseRequest {
  tool: string;
  args?: Record<string, unknown>;
  confirmed?: boolean;
}

const WRITE_TOOLS = new Set([
  "create_task",
  "update_task",
  "create_event",
  "update_event",
  "complete_task",
]);

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", {
      headers: {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
      },
    });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method Not Allowed" }, 405);
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) {
    return jsonResponse({ error: "認証トークンが必要です。" }, 401);
  }

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: authHeader } } },
  );

  const { data: userData, error: userErr } = await supabase.auth.getUser();
  if (userErr || !userData.user) {
    return jsonResponse({ error: "認証に失敗しました。" }, 401);
  }
  const userId = userData.user.id;

  let body: MuseRequest;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "リクエスト形式が不正です。" }, 400);
  }

  const tool = body.tool;
  const args = body.args ?? {};

  // 安全設計：書き込み操作はユーザー確認（confirmed: true）を必須にする
  if (WRITE_TOOLS.has(tool) && body.confirmed !== true) {
    return jsonResponse(
      {
        requires_confirmation: true,
        message: `操作「${tool}」を実行する前にユーザーの確認が必要です。confirmed: true を付けて再実行してください。`,
      },
      409,
    );
  }

  const now = new Date();
  let result: unknown;

  switch (tool) {
    // ==================== 読み取り系ツール ====================
    case "get_today_schedule":
    case "get_week_schedule":
    case "get_month_schedule": {
      const days = tool === "get_today_schedule" ? 1 : tool === "get_week_schedule" ? 7 : 31;
      const start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).toISOString();
      const end = new Date(now.getFullYear(), now.getMonth(), now.getDate() + days).toISOString();
      const { data: events } = await supabase
        .from("events")
        .select("*")
        .is("deleted_at", null)
        .gte("start_at", start)
        .lt("start_at", end)
        .order("start_at");
      result = { range: { start, end }, events: events ?? [] };
      break;
    }

    case "get_tasks": {
      const { data } = await supabase
        .from("tasks")
        .select("*")
        .is("deleted_at", null)
        .order("due_date", { ascending: true });
      result = { tasks: data ?? [] };
      break;
    }

    case "get_deadlines": {
      const limitDays = Number(args.days ?? 7);
      const until = new Date(now.getTime() + limitDays * 86400_000).toISOString();
      const { data } = await supabase
        .from("tasks")
        .select("*")
        .is("deleted_at", null)
        .neq("status", "done")
        .not("due_date", "is", null)
        .lte("due_date", until)
        .order("due_date", { ascending: true });
      result = { deadlines: data ?? [] };
      break;
    }

    case "get_shifts": {
      const { data } = await supabase
        .from("shifts")
        .select("*")
        .is("deleted_at", null)
        .order("start_at", { ascending: true });
      result = { shifts: data ?? [] };
      break;
    }

    case "get_free_time": {
      const start = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 9, 0);
      const end = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 22, 0);
      const { data: events } = await supabase
        .from("events")
        .select("start_at, end_at")
        .is("deleted_at", null)
        .gte("start_at", start.toISOString())
        .lt("start_at", end.toISOString())
        .order("start_at");
      const slots: Array<{ start: string; end: string }> = [];
      let cursor = start.getTime();
      for (const e of events ?? []) {
        const s = new Date(e.start_at).getTime();
        const en = new Date(e.end_at).getTime();
        if (s > cursor) {
          slots.push({ start: new Date(cursor).toISOString(), end: new Date(s).toISOString() });
        }
        if (en > cursor) cursor = en;
      }
      if (cursor < end.getTime()) {
        slots.push({ start: new Date(cursor).toISOString(), end: end.toISOString() });
      }
      result = { free_slots: slots };
      break;
    }

    // ==================== 書き込み系ツール ====================
    case "create_task": {
      const id = crypto.randomUUID();
      const { data, error } = await supabase
        .from("tasks")
        .insert({
          id,
          user_id: userId,
          title: String(args.title ?? "無題のタスク"),
          description: String(args.description ?? ""),
          due_date: args.due_date ?? null,
          priority: String(args.priority ?? "medium"),
          status: "todo",
          category: "task",
          source_type: "manual",
        })
        .select()
        .single();
      if (error) return jsonResponse({ error: error.message }, 400);
      result = { task: data };
      break;
    }

    case "update_task": {
      const id = String(args.id ?? "");
      const patch: Record<string, unknown> = { updated_at: now.toISOString() };
      for (const k of ["title", "description", "due_date", "priority", "status", "memo"]) {
        if (k in args) patch[k] = args[k];
      }
      const { data, error } = await supabase
        .from("tasks")
        .update(patch)
        .eq("id", id)
        .select()
        .single();
      if (error) return jsonResponse({ error: error.message }, 400);
      result = { task: data };
      break;
    }

    case "complete_task": {
      const id = String(args.id ?? "");
      const { data, error } = await supabase
        .from("tasks")
        .update({
          status: "done",
          completed_at: now.toISOString(),
          updated_at: now.toISOString(),
        })
        .eq("id", id)
        .select()
        .single();
      if (error) return jsonResponse({ error: error.message }, 400);
      result = { task: data };
      break;
    }

    case "create_event": {
      const id = crypto.randomUUID();
      const { data, error } = await supabase
        .from("events")
        .insert({
          id,
          user_id: userId,
          title: String(args.title ?? "無題の予定"),
          start_at: String(args.start_at),
          end_at: String(args.end_at),
          location: String(args.location ?? ""),
          category: String(args.category ?? "privateEvent"),
          memo: String(args.memo ?? ""),
        })
        .select()
        .single();
      if (error) return jsonResponse({ error: error.message }, 400);
      result = { event: data };
      break;
    }

    case "update_event": {
      const id = String(args.id ?? "");
      const patch: Record<string, unknown> = { updated_at: now.toISOString() };
      for (const k of ["title", "start_at", "end_at", "location", "category", "memo"]) {
        if (k in args) patch[k] = args[k];
      }
      const { data, error } = await supabase
        .from("events")
        .update(patch)
        .eq("id", id)
        .select()
        .single();
      if (error) return jsonResponse({ error: error.message }, 400);
      result = { event: data };
      break;
    }

    default:
      return jsonResponse({ error: `未対応のツールです: ${tool}` }, 400);
  }

  // 操作履歴を audit_logs へ記録
  await supabase.from("audit_logs").insert({
    user_id: userId,
    actor: "muse",
    action: tool,
    entity_type: tool.includes("task") ? "tasks" : "events",
    entity_id: String(args.id ?? "-"),
    detail: { write: WRITE_TOOLS.has(tool) },
  });

  return jsonResponse({ ok: true, tool, data: result });
});

function jsonResponse(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      "Content-Type": "application/json",
      "Access-Control-Allow-Origin": "*",
    },
  });
}
