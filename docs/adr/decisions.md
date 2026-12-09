# 設計判断の記録

設計書（[Guide_開発設計書.md](../../Guide_開発設計書.md)）からの変更・追加の判断を記録します。

---

## ADR-0001 対象OSを Windows のみにする

- **日付**：2026-12-09
- **決定**：iOS 版は作らない。Windows デスクトップのみを対象にする。
- **理由**：ユーザーの指示。iOS のビルドには macOS が必要で、現環境にない。
- **影響**
  - 設計書 §1.2「WindowsとiOSの両方に対応」、§4.1「iOSではボトムナビゲーション」、§11.2「Windows⇔iOS同期テスト」、§13「iOSでインストール・起動」は対象外。
  - **Flutter は引き続き採用**する（設計書どおり。将来ほかの OS に広げる余地を残す）。`flutter create --platforms=windows` で作成する。
  - **クラウド同期は残す**（バックアップ、将来の複数PC利用、Muse 連携の土台になるため）。ただし優先度は Phase 5 のまま。
  - UI は Windows 向け（サイドバー、マウス・キーボード操作、ウィンドウ幅に応じたレイアウト）に最適化する。

## ADR-0002 Backend API は Supabase Edge Functions

- **日付**：2026-12-09
- **決定**：Backend API を Supabase Edge Functions（TypeScript）で作る。同期と Muse 連携は必ずこの API を通す。
- **理由**：ユーザーの承認。Supabase の認証・RLS と一体で運用でき、別サーバーが不要。

## ADR-0003 Muse AI = Meta Muse（muse.ai）

- **日付**：2026-12-09
- **確認内容**（2026-12-09 時点の Web 検索。実装前に公式ドキュメントで再確認すること）
  - Muse は Meta の AI エージェント。外部サービスとは **Muse Connector Platform（muse.ai/platform）** を通して接続する。
  - 接続方式：**HTTPS で公開されたリモート MCP サーバー（Streamable HTTP）** または OpenAPI 付きの REST API。
  - 認証：OAuth によるアカウント連携が基本。
  - ツールは「読み取り / 通常の書き込み / 重要な書き込み」に分類し、重要な操作には利用者の同意が求められる。
  - 一般公開されるコネクタには Meta の審査がある。
- **決定**：設計書 §5.7 の構成（Muse → リモート MCP サーバー → Backend API → Supabase）を維持する。MCP サーバーはローカルではなく HTTPS で公開する必要がある。
- **未確認（Phase 6 で確認）**
  - 審査なしで自分だけが使う「個人用コネクタ」を登録できるか
  - OAuth の詳細な要件（認可サーバーを自前で持つ必要があるか、Supabase Auth で足りるか）

## ADR-0004 Classroom は学校配布アカウント

- **日付**：2026-12-09
- **前提**：Google Classroom には学校配布の Google Workspace for Education アカウントでログインする。
- **リスク**
  - 学校の管理者が外部アプリの接続（OAuth）を制限していると、Classroom API を使えない。
  - Google Cloud の OAuth アプリが「テスト」状態のままだと、更新トークンが 7 日で失効する。
- **対策**：Phase 4 の最初に、最小権限（`classroom.courses.readonly` / `classroom.coursework.me.readonly`）で接続テストだけを行い、使えるかを確かめてから本実装に進む。使えない場合は Classroom 連携なしで他の機能を完成させる。
- **Windows での認証**：`google_sign_in` は Windows 非対応のため、ループバック方式の OAuth（PKCE）で実装する。トークンは `flutter_secure_storage`（Windows では資格情報を DPAPI で保護）に保存し、サーバーには送らない。

## ADR-0005 未回答事項の暫定方針

ユーザーの回答がない項目は、以下で進める（変更があれば差し替える）。

| 項目 | 暫定方針 |
|---|---|
| 同期用アカウント | Supabase Auth の Google ログインに統一（Phase 5 で実装） |
| テーマ | Dark / White / Blue Black ＋「OS の設定に合わせる」 |
| 文言のトーン | ラベルは体言止め、文のメッセージは「です・ます」 |
| 書体 | Noto Sans JP と Inter をアプリに同梱（オフラインでも表示が変わらない） |
| リポジトリ | `c:\MyCode\Guide` を Git のルートにする。リモート（GitHub 等）は未設定 |

## ADR-0006 Flutter 3.50 互換のためアイコンを標準 Material Icons に変更

- **日付**：2026-12-09
- **決定**：`phosphor_flutter`（2.1.0）ではなく、Flutter 標準の Material Icons（通常時は線画 `outlined`、選択時は塗りつぶし）を採用する。
- **理由**：Flutter 3.50.2 で `IconData` が `final class` となり、`phosphor_flutter` 2.1.0 がコンパイルエラーになるため。
- **影響**：`ui-ux-pro-max` の「1つのアイコンファミリーでスタイルを統一する」ルールは標準アイコンの線画／塗りつぶしの使い分けで引き続き満たす。また、Flutter 3.47 以降の推奨に従い `package:material_ui/material_ui.dart` を使用する。
