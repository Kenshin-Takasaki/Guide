# Guide Remote MCP Adapter（Muse AI 連携用）

Meta Muse（[muse.ai/platform](https://muse.ai/platform)）から Guide の予定・タスク・シフトを安全に参照・操作するためのリモート MCP アダプターです。

## 構成（設計書 §5.7）

```text
Muse AI (muse.ai)
   ↓ HTTPS (Streamable HTTP / JSON-RPC)
Guide Remote MCP Adapter (mcp/server.ts)
   ↓ HTTPS + User JWT
Guide Backend API (Supabase Edge Function: /functions/v1/muse-api)
   ↓ RLS
Supabase PostgreSQL
```

- データベースへ直接接続せず、必ず Backend API を経由します。
- 書き込み系ツール（`create_task` / `update_task` / `complete_task` / `create_event` / `update_event`）は `confirmed: true` が無いと実行を拒否します。

## 環境変数

- `GUIDE_MUSE_API_URL`：`https://<project-ref>.supabase.co/functions/v1/muse-api`
- `SUPABASE_ANON_KEY`：Supabase の Anon / Publishable Key
- `PORT`：待受ポート（既定 8787、本番公開時は HTTPS リバースプロキシ配下または Cloudflare Workers 等へデプロイ）
