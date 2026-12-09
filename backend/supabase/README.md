# Guide Backend (Supabase)

Guide のクラウド同期および Muse AI 連携用 Backend API です。

## デプロイ手順（Supabase CLI）

```powershell
# 1. Supabase へログイン・プロジェクト紐付け
supabase login
supabase link --project-ref <あなたのプロジェクトRef>

# 2. PostgreSQL スキーマ＆RLS を適用
supabase db push

# 3. Edge Functions をデプロイ
supabase functions deploy sync
```

デプロイ後、Guide アプリの「設定 → クラウド同期」に Supabase URL・Anon Key・アカウント情報を設定すると同期が有効になります。
