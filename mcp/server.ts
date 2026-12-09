/**
 * Guide Remote MCP Adapter for Meta Muse (muse.ai/platform)
 *
 * 設計書 §5.7 に従い、データベースへ直接アクセスせず、
 * すべてのツール呼び出しを Guide Backend API (/functions/v1/muse-api) へ転送する。
 */

import http from "node:http";

const PORT = Number(process.env.PORT ?? 8787);
const GUIDE_API_URL = process.env.GUIDE_MUSE_API_URL ?? "";
const SUPABASE_ANON_KEY = process.env.SUPABASE_ANON_KEY ?? "";

interface ToolDef {
  name: string;
  description: string;
  readOnly: boolean;
  inputSchema: Record<string, unknown>;
}

const TOOLS: ToolDef[] = [
  { name: "get_today_schedule", description: "今日の予定を取得します", readOnly: true, inputSchema: { type: "object", properties: {} } },
  { name: "get_week_schedule", description: "今週（7日間）の予定を取得します", readOnly: true, inputSchema: { type: "object", properties: {} } },
  { name: "get_month_schedule", description: "今月（31日間）の予定を取得します", readOnly: true, inputSchema: { type: "object", properties: {} } },
  { name: "get_tasks", description: "タスク一覧を取得します", readOnly: true, inputSchema: { type: "object", properties: {} } },
  { name: "get_deadlines", description: "期限が近い未完了タスクを取得します", readOnly: true, inputSchema: { type: "object", properties: { days: { type: "number", default: 7 } } } },
  { name: "get_shifts", description: "アルバイトのシフト一覧を取得します", readOnly: true, inputSchema: { type: "object", properties: {} } },
  { name: "get_free_time", description: "今日の空き時間枠（9:00〜22:00）を計算します", readOnly: true, inputSchema: { type: "object", properties: {} } },
  { name: "create_task", description: "新しいタスクを作成します（確認必須）", readOnly: false, inputSchema: { type: "object", required: ["title", "confirmed"], properties: { title: { type: "string" }, due_date: { type: "string" }, priority: { type: "string", enum: ["high", "medium", "low"] }, confirmed: { type: "boolean" } } } },
  { name: "update_task", description: "タスクを更新します（確認必須）", readOnly: false, inputSchema: { type: "object", required: ["id", "confirmed"], properties: { id: { type: "string" }, title: { type: "string" }, status: { type: "string" }, confirmed: { type: "boolean" } } } },
  { name: "complete_task", description: "タスクを完了にします（確認必須）", readOnly: false, inputSchema: { type: "object", required: ["id", "confirmed"], properties: { id: { type: "string" }, confirmed: { type: "boolean" } } } },
  { name: "create_event", description: "新しい予定を作成します（確認必須）", readOnly: false, inputSchema: { type: "object", required: ["title", "start_at", "end_at", "confirmed"], properties: { title: { type: "string" }, start_at: { type: "string" }, end_at: { type: "string" }, location: { type: "string" }, confirmed: { type: "boolean" } } } },
  { name: "update_event", description: "予定を更新します（確認必須）", readOnly: false, inputSchema: { type: "object", required: ["id", "confirmed"], properties: { id: { type: "string" }, title: { type: "string" }, confirmed: { type: "boolean" } } } },
];

const server = http.createServer(async (req, res) => {
  if (req.url === "/health" && req.method === "GET") {
    return sendJson(res, 200, { status: "ok", tools: TOOLS.length });
  }

  if (req.url !== "/mcp" || req.method !== "POST") {
    return sendJson(res, 404, { error: "Not Found" });
  }

  const bodyRaw = await readBody(req);
  let rpc: { id?: unknown; method?: string; params?: Record<string, unknown> };
  try {
    rpc = JSON.parse(bodyRaw);
  } catch {
    return sendJson(res, 400, { jsonrpc: "2.0", error: { code: -32700, message: "Parse error" } });
  }

  if (rpc.method === "initialize") {
    return sendJson(res, 200, {
      jsonrpc: "2.0",
      id: rpc.id,
      result: {
        protocolVersion: "2025-03-26",
        capabilities: { tools: {} },
        serverInfo: { name: "guide-mcp-adapter", version: "1.0.0" },
      },
    });
  }

  if (rpc.method === "tools/list") {
    return sendJson(res, 200, {
      jsonrpc: "2.0",
      id: rpc.id,
      result: {
        tools: TOOLS.map((t) => ({
          name: t.name,
          description: t.description,
          inputSchema: t.inputSchema,
          annotations: { readOnlyHint: t.readOnly },
        })),
      },
    });
  }

  if (rpc.method === "tools/call") {
    const authHeader = req.headers.authorization;
    if (!authHeader?.startsWith("Bearer ")) {
      return sendJson(res, 401, { jsonrpc: "2.0", id: rpc.id, error: { code: -32001, message: "Authorization Bearer token required" } });
    }
    if (!GUIDE_API_URL.startsWith("https://")) {
      return sendJson(res, 500, { jsonrpc: "2.0", id: rpc.id, error: { code: -32002, message: "GUIDE_MUSE_API_URL (https://) is not configured" } });
    }

    const name = String(rpc.params?.name ?? "");
    const args = (rpc.params?.arguments as Record<string, unknown>) ?? {};
    const confirmed = args.confirmed === true;

    const apiRes = await fetch(GUIDE_API_URL, {
      method: "POST",
      headers: {
        Authorization: authHeader,
        apikey: SUPABASE_ANON_KEY,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ tool: name, args, confirmed }),
    });
    const apiJson = await apiRes.json();

    return sendJson(res, 200, {
      jsonrpc: "2.0",
      id: rpc.id,
      result: {
        content: [{ type: "text", text: JSON.stringify(apiJson, null, 2) }],
        isError: !apiRes.ok,
      },
    });
  }

  return sendJson(res, 400, { jsonrpc: "2.0", id: rpc.id, error: { code: -32601, message: "Method not found" } });
});

server.listen(PORT, () => {
  console.log(`Guide MCP Adapter listening on port ${PORT}`);
});

function readBody(req: http.IncomingMessage): Promise<string> {
  return new Promise((resolve) => {
    const chunks: Buffer[] = [];
    req.on("data", (c) => chunks.push(Buffer.from(c)));
    req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
  });
}

function sendJson(res: http.ServerResponse, status: number, data: unknown) {
  res.writeHead(status, { "Content-Type": "application/json; charset=utf-8" });
  res.end(JSON.stringify(data));
}
