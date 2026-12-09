// Guide Backend API: /sync (Supabase Edge Function)
// 設計書 §7（Offline-first 同期・重複防止・競合検出）および §9（JWT認証・RLS）準拠

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const ALLOWED_TABLES = new Set([
  "events",
  "recurrences",
  "recurrence_exceptions",
  "shifts",
  "tasks",
  "monthly_templates",
  "classroom_items",
  "app_settings",
]);

interface SyncOperation {
  operation_id: string;
  entity_type: string;
  entity_id: string;
  operation: "upsert" | "delete";
  base_version: number;
  payload: Record<string, unknown>;
}

interface SyncRequest {
  device_id: string;
  since?: string | null;
  operations: SyncOperation[];
}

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

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

  // ユーザーの JWT を引き継いで RLS を強制適用する
  const supabase = createClient(supabaseUrl, supabaseAnonKey, {
    global: { headers: { Authorization: authHeader } },
  });

  const { data: userData, error: userErr } = await supabase.auth.getUser();
  if (userErr || !userData.user) {
    return jsonResponse({ error: "認証に失敗しました。再ログインしてください。" }, 401);
  }
  const userId = userData.user.id;

  let body: SyncRequest;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "リクエスト形式が不正です。" }, 400);
  }

  const appliedIds: string[] = [];
  const conflicts: Array<Record<string, unknown>> = [];
  const serverNow = new Date().toISOString();

  // 1. Push 処理（冪等性チェック + 楽観的ロックによる競合検出）
  for (const op of body.operations ?? []) {
    if (!ALLOWED_TABLES.has(op.entity_type)) continue;

    // 冪等性チェック：すでに適用済みの operation_id ならスキップ
    const { data: dup } = await supabase
      .from("sync_idempotency")
      .select("operation_id")
      .eq("operation_id", op.operation_id)
      .maybeSingle();

    if (dup) {
      appliedIds.push(op.operation_id);
      continue;
    }

    const { data: existing } = await supabase
      .from(op.entity_type)
      .select("*")
      .eq("id", op.entity_id)
      .maybeSingle();

    if (existing && Number(existing.version) !== Number(op.base_version)) {
      // 競合を検出：無条件上書きせずクライアントへ返す
      conflicts.push({
        operation_id: op.operation_id,
        entity_type: op.entity_type,
        entity_id: op.entity_id,
        local_version: op.base_version,
        remote_version: existing.version,
        local_payload: op.payload,
        remote_payload: existing,
      });
      continue;
    }

    const nextVersion = existing ? Number(existing.version) + 1 : 1;
    const record: Record<string, unknown> = {
      ...op.payload,
      id: op.entity_id,
      user_id: userId,
      version: nextVersion,
      updated_at: serverNow,
    };
    if (op.operation === "delete") {
      record.deleted_at = record.deleted_at ?? serverNow;
    }

    const { error: upsertErr } = await supabase
      .from(op.entity_type)
      .upsert(record, { onConflict: "id" });

    if (upsertErr) {
      return jsonResponse({ error: `保存に失敗しました: ${upsertErr.message}` }, 500);
    }

    await supabase.from("sync_idempotency").insert({
      operation_id: op.operation_id,
      user_id: userId,
    });

    await supabase.from("audit_logs").insert({
      user_id: userId,
      actor: "app",
      action: op.operation,
      entity_type: op.entity_type,
      entity_id: op.entity_id,
      detail: { device_id: body.device_id, version: nextVersion },
    });

    appliedIds.push(op.operation_id);
  }

  // 2. Pull 処理（since 以降の差分を取得）
  const changes: Record<string, unknown[]> = {};
  for (const table of ALLOWED_TABLES) {
    let query = supabase.from(table).select("*");
    if (body.since) {
      query = query.gt("updated_at", body.since);
    }
    const { data } = await query;
    changes[table] = data ?? [];
  }

  return jsonResponse({
    server_time: serverNow,
    applied_operation_ids: appliedIds,
    conflicts,
    changes,
  });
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
