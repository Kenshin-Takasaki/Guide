# Guide

学校・仕事・日常生活・プライベートの予定とタスクをまとめて管理する、個人用のライフマネジメントアプリです（Windows 版）。

## ドキュメント

| ファイル | 内容 |
|---|---|
| [Guide_開発設計書.md](Guide_開発設計書.md) | 開発設計書（基準） |
| [docs/adr/decisions.md](docs/adr/decisions.md) | 設計判断の記録（設計書からの変更点） |
| [design-system/guide/MASTER.md](design-system/guide/MASTER.md) | デザインシステム（色・文字・余白・アニメーション・文言） |

## フォルダ構成

```text
Guide/
├─ docs/            設計資料・判断記録
├─ design-system/   デザインルール（ui-ux-pro-max ＋ jp-ui-ux）
├─ app/             Flutter アプリ（Windows）            ※Phase 1 で作成
├─ backend/         Supabase（DB・RLS・Edge Functions） ※Phase 5 で作成
└─ mcp/             Muse 連携用 MCP サーバー           ※Phase 6 で作成
```

## 開発環境

- Flutter SDK（stable）
- Visual Studio 2022 以降の「C++ によるデスクトップ開発」ワークロード（Windows アプリのビルドに必須）
- Git

確認コマンド：

```powershell
flutter doctor
```

`Windows Version` と `Visual Studio - develop Windows apps` に ✓ が付いていれば準備完了です。
