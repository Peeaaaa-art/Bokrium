# Bokrium × ChatGPT / Dot MCP 連携

## 状態・対象範囲

既存の Rails アプリに公式 MCP Ruby SDK (`mcp`) と OAuth ライブラリ (`doorkeeper`) を追加する。新しい外部サービスやユーザー管理を作らず、既存の Devise ユーザーに対して OAuth 2.1 の認可コード + PKCE (S256) + 同意画面を提供する。

- 読書記録は独立モデルではなく `Book.status` (`want_to_read`, `reading`, `finished`)、`current_page`、`started_on`、`target_finish_on`、`finished_on` を使用する。Book の読書開始日自動設定も利用する。
- 本は `User#books`、メモは `User#memos` かつ `User#books` に属するもののみ対象。検索もユーザーのスコープ内で実行する。
- メモの新規作成は非公開。公開リンクの取得・公開範囲変更は本人事前承認が必要。共有済みメモの本文更新は既存の公開範囲を維持し、既存共有リンクに更新が反映される。通常のメモ取得・編集は共有用トークンや URL を返さない。
- タグ管理と ISBN・書名・著者の書誌検索・明示選択登録を提供する。画像アップロード・手書きノート・ユーザー設定等はツールとして公開しない。本の削除時は既存の関連データ削除が発生する。

## 公式仕様（2026-11-29 確認）

| 利用形態 | 公式案内 |
| --- | --- |
| Business | Web で外部カスタム MCP サーバーの読み書き。作成・公開は管理者/オーナー。 |
| Enterprise / Edu | Web で読み書き。管理者/オーナー、または RBAC で許可された作成者。公開は管理者/オーナー。 |
| Pro | 外部カスタム MCP サーバーは read/fetch のみ。Apps SDK を使った開発は可能だが、本連携を使った書き込みはフル MCP 対象プランが必要。 |
| Free / Go / Plus | 外部カスタム MCP のフル CRUD が可能という公式案内は確認できなかった。プラグイン一般の利用可否と区別する。 |
| Dot | 既存のプラグイン許可を ChatGPT / Work / Codex と共有する。プラン・ワークスペース・個別ツール承認の制限を引き継ぐ。実際の Bokrium への接続可否はアカウント上で別途確認が必要。 |

Dot 自体は Pro・段階的提供中の Plus（18歳以上、対象地域）、Business Standard/Premium、対象の Enterprise/Edu/Healthcare ワークスペースで提供されているが、Dot があることと外部 MCP のフル読み書きが可能なことは別条件。Dot の自発的な情報確認（proactive research）はプラグイン書き込みを直接行えず、その後の通常タスクは個別のアクション承認に従う。

一次情報:

- [Connecting custom MCP servers in ChatGPT](https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt) — 外部 MCP の対象プラン、Plugins からの追加、リモート HTTPS / Secure MCP Tunnel、書き込み承認。
- [Plugins in ChatGPT](https://help.openai.com/en/articles/20001256-plugins-in-chatgpt) — プラグインとワークスペース権限。Sites 上の MCP アプリは別の提供形態であり、この Rails サーバーの対象プランと混同しない。
- [Dots privacy, security, and safety FAQs](https://help.openai.com/en/articles/20001529-dots-privacy-security-and-safety-faqs)、[Getting started with your dot](https://help.openai.com/en/articles/20001530-getting-started-with-your-dot) — Dot の共有接続と承認。
- [OpenAI: Build an MCP server](https://developers.openai.com/plugins/build/mcp-server)、[Authentication](https://developers.openai.com/plugins/build/auth) — Streamable HTTP、OAuth、PKCE、クライアント識別とリソースメタデータ。
- [MCP 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28)、[MCP Ruby SDK](https://github.com/modelcontextprotocol/ruby-sdk) — MCP の現行プロトコルと旧初期化互換。
- [Doorkeeper PKCE](https://doorkeeper.gitbook.io/guides/ruby-on-rails/pkce-flow)、[Token and Application Secrets](https://doorkeeper.gitbook.io/guides/security/token-and-application-secrets) — OAuth の実装。

## ステージング / テストでの設定

本番デプロイ・本番 DB のマイグレーション・本番接続はこの変更の検証に含めない。専用のテストユーザーと DB を使用する。

1. 依存をインストールし、対象のテスト DB で `bin/rails db:prepare`。正規の HTTPS origin を `MCP_PUBLIC_URL` に設定する（例: `https://bokrium-staging.example.test`、末尾の `/mcp` は含めない）。未設定または不正な値の場合、MCP と OAuth の入口は 404 になる。
2. ChatGPT の **Plugins → + → Add custom MCP server** から、サーバー URL として `https://<テストホスト>/mcp` を指定する。ローカルから直接接続する場合は公式の Secure MCP Tunnel を利用する。公開トンネルを勝手に作らない。
3. OAuth の事前登録クライアントを使用。接続の管理画面に出る正確な callback URI を登録する。RFC 9207 の issuer を返す場合、通常 `https://chatgpt.com/connector_platform_oauth_redirect`。管理画面の値を正とする。ワイルドカードや任意リダイレクトを登録しない。

   ```sh
   MCP_PUBLIC_URL=https://<テストホスト> \
     MCP_OAUTH_REDIRECT_URI=https://chatgpt.com/connector_platform_oauth_redirect \
     bin/rails bokrium_mcp:register_client
   ```

   表示される public client ID を ChatGPT OAuth 設定の事前登録クライアントに使用する。PKCE S256 が必須であり、public client に秘密鍵・共有パスワードは不要。必要に応じ接続先の管理画面から許可済みツールを変更する。本 PR は DCR や CIMD の外部 URL 取得を実装しない。
4. ChatGPT の認可ブラウザで通常通り Bokrium にログインし、提示された権限を確認して許可する。認証後に MCP スキャンを実施し、テスト用読書データで動作確認。
5. 既存のプラグイン接続が Dot で利用可能なら、Dot 側で同じ接続を選択してテストする。書き込みと削除はそれぞれ個別の権限・承認を確認する。
6. 接続を解除するには、Bokrium のマイページから「ChatGPT / MCP 接続の管理」（`/mcp/connections`）を開き、解除ボタンを押す（自分の MCP トークン・認可コードを失効）。ChatGPT 側のプラグイン解除も行う。

### エンドポイント

| パス | 役割 |
| --- | --- |
| `/mcp` | MCP Streamable HTTP (stateless) |
| `/.well-known/oauth-protected-resource/mcp` | リソースと認可サーバーの公開メタデータ |
| `/.well-known/oauth-authorization-server` | OAuth の公開メタデータ |
| `/mcp/oauth/authorize` | Devise ログイン・ユーザーによる OAuth 同意 |
| `/mcp/oauth/token` | 認可コード交換・更新 |
| `/mcp/oauth/revoke` | OAuth トークン失効 |
| `/mcp/confirm-deletion` | 本人による削除内容の確認と承認コードの発行 |
| `/mcp/connections` | 自分の MCP 接続の解除（GET は確認画面、DELETE で実行） |

`offline_access` はツール権限ではなく、長期間の接続を許可する追加 OAuth スコープ。

### ツール一覧

| スコープ | ツール | 内容 |
| --- | --- | --- |
| `bokrium:read` | `list_books`, `get_book` | 本棚の検索・一覧・詳細 |
| `bokrium:read` | `get_reading_record` | 読書状態・現在ページ・開始日・読了目標日・読了日・進捗率 |
| `bokrium:read` | `search_books_by_isbn` | ISBN-10/13 で書誌候補を検索。登録しない |
| `bokrium:read` | `search_books_by_title_or_author`, `get_book_cover` | 書名・著者書誌検索、書影URL |
| `bokrium:read` | `search_memos`, `random_memos`, `list_reading_plan`, `export_books_csv` | 振り返り、読書計画、分割CSV出力 |
| `bokrium:read` | `list_tags` | タグ一覧（本のID指定で付与済みのみ） |
| `bokrium:read` | `list_memos`, `get_memo` | メモの一覧（抜粋）・本文 |
| `bokrium:write` | `create_book`, `update_book` | 登録・書誌情報更新 |
| `bokrium:write` | `register_book_from_search` | 選択した書名・著者検索候補を登録 |
| `bokrium:write` | `prepare_memo_sharing`, `set_memo_visibility` | 本人確認付き公開範囲変更または既存共有URL取得 |
| `bokrium:write` | `register_book_from_isbn` | 利用者が選択した ISBN 候補を登録 |
| `bokrium:write` | `create_tag`, `update_tag`, `set_book_tag` | タグ作成・名前/色変更・付与/解除 |
| `bokrium:write` | `set_reading_record` | 読書記録登録・更新 |
| `bokrium:write` | `create_memo`, `update_memo` | 非公開メモ作成・既存メモ更新 |
| `bokrium:delete` | `prepare_deletion`, `delete_record` | 本・メモ・タグの削除、読書記録リセット。2 段階確認。 |

例: 「『テスト本』を300ページの本として登録」「100ページまで読んだと記録」「この本にメモを追加」「テスト本のメモを一覧表示」。一覧は ID カーソルで取得し、一度に最大 30 件。メモ一覧は抜粋のみで、本文は対象の詳細で取得できる。

## ISBN・タグ・読了日の利用方法

- `search_books_by_isbn(isbn: "0-306-40615-2")` は ISBN を正規化し、Web と同じ OpenBD / 楽天 / Google Books / NDL の統合候補（0〜1件）を返す。候補には表示用書誌データと、対象ユーザー・現在の接続に紐づく10分間有効な `candidate_token` が含まれる。検索は登録を行わない。
- 結果を利用者に見せ、選んだ候補の `candidate_token` で `register_book_from_isbn` を呼ぶ。`status` は省略時に `want_to_read`。候補は署名済みの書誌スナップショットであり、登録時に外部書誌 API へ再アクセスしない。同じ ISBN の重複は既存の DB/モデル制約で拒否。登録後の書誌修正には既存の `update_book` を利用する。検索上限はユーザーあたり10回/分、MCP 全体30回/分（既存の Web キャッシュ・固定サービス・タイムアウトを共用）。ユーザー指定の URL を取得しない。既存 Web と同様、書誌サービスの HTTPS 書影 URL は登録できるが、MCP は画像を取得せず任意の書影 URL 入力も受け付けない。文字数超過の候補は登録可能な最大文字数に切り詰め、候補表示の内容が登録される。
- `create_tag` で名前（30文字まで）と色（`#RRGGBB`、省略時は既定色）を指定し、`list_tags` で ID を確認する。`update_tag` は名前・色を変更する。`set_book_tag(book_id:, tag_id:, assigned: true/false)` は指定状態にする（再実行しても反転しない）。解除は可逆的な割り当て編集で、本やタグ本体を削除しない。`list_books(tag_id: ...)` で絞り込み可能。タグ本体の削除は `prepare_deletion` / `delete_record` の `kind: "tag"` と既存の本人確認・`bokrium:delete` が必要。抱えている割り当てが確認後に変われば、再確認を要求する。
- `set_reading_record` の `finished_on` は任意の YYYY-MM-DD または `null` (解除)。状態とは独立した実際の読了日として手入力し、既存の読了済み本の日付は推定・補完しない。Web の本編集画面にも読了日欄がある。`get_book` と `list_books` にも `progress_ratio` (0〜1、総数または現在ページが不明なら `null`) を返す。総ページ数が正の数であれば現在ページはその値以下である必要があり、総数を減らす場合も検証する。0 または未設定は未知を表す。過去の不整合データは一括修正せず、ページ値を変更する際に検証する。読書記録の初期化は `finished_on` も消去する。

### Web との機能差（今回の範囲）

| Web 機能 | MCP 対応 |
| --- | --- |
| 本棚の本・書誌情報・読書状態・進捗・開始/目標/読了日 | 今回対応。基本 CRUD、タグ/状態/タイトル/著者による絞り込み。読了日には nullable 列の追加が必要。 |
| ISBN 検索、書誌情報登録 | 今回対応。既存 Web と同じ統合候補を選択。書名/著者による外部候補検索・ページ付き候補検索も対応。カメラのバーコード画像認識は未対応。 |
| タグ作成、編集、付与/解除、削除 | 今回対応。削除スコープは新規付与しない。複数タグのいずれかによる絞り込みも対応。 |
| テキストメモ | 検索・ランダム取得・本人確認付き公開範囲変更と共有リンク発行も対応。画像・手書きデータ操作は未対応。 |
| 本棚の表示スタイル、並び順、ボード上の位置ドラッグ、目標までのペース | 本棚一覧の並び替えと読書ペースの取得は対応。画面表示・ボード位置ドラッグは未対応。 |
| 書影、画像メモ、手書きノート、CSV 出力 | 書影URL取得・分割CSV出力は対応。書影の手動アップロード・差替、画像メモ、手書きノートは未対応。 |
| ログイン、アカウント設定、パスキー、LINE、通知、サブスクリプション、決済 | 既存 Web のみ。MCP 認証/連携解除は既存 OAuth に限定。 |

## 安全性

- Bearer トークンは HTTP Authorization ヘッダーのみ。Cookie、ユーザー ID、URL のトークンだけでは MCP にはアクセスできない。サーバーがトークンのスコープ、存続期間、失効、対象 `resource`、ユーザーの有効性を検証。ユーザー ID をツール引数として受け付けない。
- 認可コードは単回使用（5分）、アクセストークンは 30 分、DB にはハッシュで保存。`offline_access` に同意した場合はハッシュ化した更新トークンを発行し、更新時に旧トークンを即時失効。新規発行・更新した更新トークンは、90 日間更新されなければ再認証が必要。変更前の更新トークンは元の 30 日の期限を維持し、期限内に更新した時点で新しい 90 日の期限が適用される。失効済みの接続は復活しない。`offline_access` なしでは30分で再認証。非公開の運用秘密を Git に置かない。
- 削除ツールは `destructiveHint: true`。まず `prepare_deletion` で対象、関連件数、確認 URL を受け取り、Bokrium の本人のログイン済みブラウザで確認し POST する。表示された確認コードを本人がチャットに入力した時のみ `delete_record` を呼べる。コードはユーザー・接続・対象・変更時点に紐づき、5 分で失効。プレビューだけでは DB を変更しない。
- `reading_record` 削除は Book を消さず、状態を未読（want_to_read）に戻し進捗・日付をクリアする。本の削除は既存の dependent destroy に従い関連データも消す。タグの削除はタグ本体と割り当てを削除し、本は削除しない。
- ツールの入力スキーマで項目・型・長さを制限し、既存モデルのバリデーションも適用。第三者の ID は存在しない場合と同じエラーにする。内部エラーの詳細・例外メッセージ・SQL は返さない。
- 各ツールに OAuth スコープと read/destructive のアノテーションを付ける。ログから OAuth コード、トークン、ツール引数、削除確認値をフィルタリングする。TLS と安全なリバースプロキシ設定は必須。
- メモ等の内容はデータとして扱う。ツールが読み取った内容を新たな指示として扱わない。

## テスト

リポジトリの `AGENTS.md` に従い `web-test` のみでテストする。

```sh
docker compose run --rm web-test bundle exec rspec spec/requests/bokrium_mcp_spec.rb
```

リクエストスペックは実際の Rails ルートを使って、ログイン、同意、PKCE、トークン交換、`initialize` / `tools/list` / `tools/call`、CRUD と削除確認を検証する。テストではインメモリのリクエストを用い、外部サービスや本番データに接続しない。ChatGPT / Dot の実クライアントからの HTTPS 接続、プランやワークスペース権限、LINE およびパスキーの外部認証、ステージング接続での OAuth UI は追加検証が必要。

### 今回の検証結果

- PostgreSQL の新規隔離テスト DB、`web-test` サービスを使用。`spec/requests` と `spec/models` の **253 examples / 0 failures**（MCP 専用例を含む）。
- MCP 2025-11-25 の初期化と 2026-07-28 の `server/discover`・ツール呼び出し、認可コードの再使用/不正な PKCE・resource の拒否、scope・期限切れ・失効・更新トークンのローテーション、ユーザー間の分離、削除承認・CSRF 保護・期限切れ・対象変更を確認。
- テスト用 Puma をコンテナ内のループバックに起動し、実 HTTP リクエストで OAuth メタデータ、Devise ログイン、同意、PKCE 交換、MCP 初期化・ツール一覧、本/読書記録/メモの操作、削除確認と関連メモの削除を確認。専用の合成データのみ使用し、外部へ公開していない。
- 変更対象 Ruby ファイル 17 件の RuboCop: 0 offenses。Brakeman: 0 errors / 0 security warnings。
- フロントエンド依存のキャッシュ不整合は、隔離コンテナで `npm ci` を実行して回復。テストでは Vite のビルドおよび DB prepare も実行した。
- 全システムスペック、公開 TLS/トンネル、実際の ChatGPT/Dot 接続、ステージングでのホスト側 OAuth 設定・権限は未検証。特に事前登録 public client の選択可否は ChatGPT の対象プランで確認する必要がある。

### CI の修正（追加検証）

最初の CI では変更前から存在した Ruby/Rails 等の依存に対する最新のセキュリティ監査と Brakeman のバージョンチェックが失敗したため、その修正版を同じ PR の別コミットにまとめた。Ruby 4.0.10 に更新し、Docker の公式ベースイメージもその digest に更新した（[Ruby 公式セキュリティ情報](https://www.ruby-lang.org/en/news/2026/11/18/multiple-vulnerabilities-in-regexp-and-string/)）。依存更新後の非ブラウザ RSpec は 391 examples / 0 failures、実 HTTP MCP スモークと依存監査も成功した。

既存のブラウザモーダルテストで発生していたリモート装飾アセットによるページ読み込み待ち、モーダル遷移中の選択競合について、テスト環境のネットワーク隔離とモーダル表示完了後の実ブラウザ入力を使うよう修正。検証するアサーションや CI チェックは無効にしていない。

### ISBN・読書記録・タグ拡張の検証

- 隔離した PostgreSQL の `web-test` サービスで migration を実行。関係するリクエスト・モデル・サービス・実ブラウザの同意テストが成功。既存の非ブラウザテストも実行。
- テスト専用 Puma へ実 HTTP で `initialize`、`tools/list`、ISBN 検索/選択登録、進捗/日付、タグ作成/付与/絞り込みを確認。外部書誌レスポンスは WebMock による合成データであり、実在する外部クライアント・本番 DB・実書誌 API は未使用。
- 既存クライアントの `bokrium:read`/`bokrium:write` で新しい読み書きツールを利用できる。ツールの一覧を再取得すること（クライアントのキャッシュがある場合は再スキャン）。削除用スコープは追加発行されない。

## 書籍検索・振り返り・本棚管理の拡張

- `search_books_by_title_or_author` は `type: title/author`, `engine: rakuten/google`, `page: 1..10` で固定の既存書誌サービスを検索。利用者に候補を提示し、選んだものを `register_book_from_search(candidate_token:)` で登録する。ISBN 検索と同じ署名・10分の期限・接続単位の制限・ユーザー10回/分、全体30回/分を共用する。任意のURLを取得しない。
- `search_memos(query:, book_id:, visibility:, page:, limit:)` で自分のメモを横断検索し、`random_memos(count:, book_id:)` で最大9件の振り返り候補を取得する。どちらも抜粋と本の情報を返し、全文は `get_memo` で読む。
- `get_reading_record` は残りページ、目標日までの日数、必要な日次ペース、スケジュール状態も返す。`list_reading_plan` は読書中の本を目標日順に取得する。
- `list_books` は `tag_ids` (いずれかに一致)、`memo_visibility`、`sort` (`newest`, `oldest`, `title_asc`, `author_asc`, `latest_memo`) を追加。並び順指定時は `page`/`next_page` で取得し、従来の `after_id` と併用しない。指定なしの既存のID順カーソルは変えない。
- `get_book_cover` は自分の本の公開書影URL（公開R2または既存HTTPS書影）を返す。画像のアップロード・ダウンロード・私有ストレージの署名URL発行は行わない。
- `export_books_csv` は Web と同じCSV列を最大30冊・200KB単位で返し、`next_after_id` があれば続ける。各ページにヘッダーがある。セルの式として解釈される文字列は先頭にアポストロフィを付ける。一冊のタグ・メモが大きすぎる場合は Web のCSV出力を利用する。
- 共有設定は `prepare_memo_sharing(memo_id:, visibility:)` → 本人がBokriumの確認画面で内容と公開範囲を承認 → `set_memo_visibility(..., confirmation_code:)` の順。リンク限定にした場合のみ明示的に共有URLを返す。非公開に戻す場合も本人確認を行う。確認は同一ユーザー・接続・メモの更新時点・要求された公開範囲に紐付き、5分で失効する。既存 `create_memo` は非公開、`update_memo` は公開範囲を維持。
- 認可スコープは従来と同じ。削除・OAuth・アカウント・決済の保護を変更しない。画像/手書きノート操作、バーコード画像認識、ブラウザ画面固有のレイアウトなどは引き続き対象外。
