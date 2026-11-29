  # Bokrium
  
  🌐 **サービスURL:** [https://bokrium.com](https://bokrium.com)
  
  [![Image from Gyazo](https://i.gyazo.com/339ded291d706d0b69c11956dbf3732c.png)](https://gyazo.com/339ded291d706d0b69c11956dbf3732c)
   
  ## 目次
  
  - [📖 Bokriumとは](#-bokriumとは)
  - [🎯 こんな方におすすめ](#-こんな方におすすめ)
  - [🛠 開発の背景](#-開発の背景)
  - [✨ アプリ機能紹介](#-アプリ機能紹介)
    - [📧 ユーザー登録](#-ユーザー登録)
    - [🤳📚 書籍登録](#-書籍登録)
    - [📚👀 本棚](#-本棚)
    - [🔍 快適な検索と閲覧体験](#-快適な検索と閲覧体験)
    - [📝 メモ機能](#-メモ機能)
    - [📓 手書きノート機能](#-手書きノート機能)
    - [🗺 読書戦略ボード](#-読書戦略ボード)
    - [💌 ランダム通知機能](#-ランダム通知機能)
    - [🎁 支援機能](#-支援機能)
    - [📤 データエクスポート](#-データエクスポート)
	  - [🛠 使用技術](#-使用技術)
		  - [📡 インフラ構成図](#-インフラ構成図)
		  - [🗂 データベース設計図](#-データベース設計図物理erd--rails前提)
		  - [📋 開発環境](doc/development.md)
  ## 📖 Bokriumとは
  
  読書を「知識として蓄積し、身体化する」ことを目指す読書管理アプリです。 
  書籍の登録からメモ・画像・タグの追加、公開設定、ランダム通知などを備え、読書の記録を繰り返し見直せる設計。
  得た知識を記憶にとどめ、日々の選択や行動に結びつけるための、実践的なツールです。
    
  ## 🎯 こんな方におすすめ
  
  - 本は好きだけど、読んだ内容を活かせていない  
  - 同じ本をうっかり重複して買ってしまう  
  - 自分の蔵書を整理して把握したい  
  - 読書メモや気づきをあとで見返したい
  - スマホに本のスクリーンショット画像が溜まってしまう
  
  ## 🛠 開発の背景
  
  書籍を管理するアプリをいくつか試してみましたが、自分が本当に使いたいと思えるものには出会えませんでした。
  ならば、自分で作ってしまおう——。そんなシンプルな衝動が、Bokriumの出発点です。
  
  かつて書店員として本に囲まれながら働き、日常的に読書を続けるなかで、こう感じるようになりました。
  
  **読書とは、知識をただ増やす行為ではなく、それを必要なときに取り出し、現実の中で活かしてこそ意味があるのだと。**
  
  Bokriumは、そのための場です。知識を、思い出しやすく、取り出しやすい形で格納する。
  単なる記録ではなく、再び触れたくなるような形で残す。
  メモやタグ、画像、そして偶然性のある再会——。
  本と向き合った時間を、静かに、でも確かに、日常へとつなげてくれる場所を目指して、このアプリを作りました。
  
  ## ✨ アプリ機能紹介
  
  <h3 align="center">📧 ユーザー登録</h3>
  
  | メール認証とLINEログインの両対応 |
  |-------------------------|
  | <p align="center">[<img src="https://i.gyazo.com/b3a227e6b54caa8893d1708fa3fd1bfc.png" alt="ログイン画面" width="100%">](https://i.gyazo.com/b3a227e6b54caa8893d1708fa3fd1bfc)</p> |
  | アカウント登録にはDeviseによるメール認証を採用しており、安全性を確保しつつ、確認メールのリンクをクリックするだけで、そのままログイン状態になります。登録後のパスワード再設定も、メール送信によるリンク経由で安心して実施可能です。また、LINEログインにも対応しており、メールアドレスやパスワードの入力なしで、ワンタップで簡単に登録・ログインができます。 |
  
  <br><h3 align="center">🤳📚 書籍登録</h3>
  
  | バーコードスキャン | キーワード検索 |
  |------------------|---------------------|
  | <p align="center"><a href="https://gyazo.com/88615713f29c4da2bd917487a84d9f53"><img src="https://i.gyazo.com/88615713f29c4da2bd917487a84d9f53.gif" width="250" alt="バーコードスキャンGIF"></a></p> | <p align="center"><img src="https://github.com/user-attachments/assets/56efe725-fb4a-49a2-91d4-3e35a34cc117" width="250" alt="キーワード検索"></p> |
  | <p align="center">ZXing[^1]を用いたクライアントサイドのバーコードスキャン機能。取得したISBNを非同期で送信し、複数のAPIから書誌情報を統合取得します。</p> | <p align="center">タイトル・著者をもとに、楽天（openapi.rakuten.co.jp）・Google Booksを切り替えて検索可能。ISBNでの検索も可能。</p> |
  
  <details>
  <summary><strong>🦓📚 ISBN登録処理の全体フロー</strong></summary>
  
  <pre>
  📱 スマホでバーコードをスキャン（🦓ZXing）   ⌨️ ユーザーが手動でISBNを入力
               │                                      │
               ▼                                      ▼
     ISBNを直接取得（正規フォーマット）       ✅ IsbnCheckサービス群でバリデーション処理
                                          ├─ ハイフン・スペース除去や "X" の正規化  
                                          ├─ ISBN-10 → ISBN-13 自動変換  
                                          ├─ チェックデジットによる妥当性検証  
                                          └─ I18n 対応の適切なメッセージ表示  
  
               └─────── 📘 正常なISBNが取得されたら ───────┘
                                   ▼
            🌐 ISBNをもとに書誌情報を取得（以下の順で呼び出し）  
             ├─ ① openBD  
             ├─ ② Rakuten Books API（openapi.rakuten.co.jp / 2017-04-04）  
             ├─ ③ Google Books API  
             └─ ④ 国立国会図書館サーチAPI（NDL API）  
     
    ▼───  🧩 各APIから取得した情報は、不足項目を補完するかたちで統合  -──▼
     ▼──     → タイトル・著者・出版社・書影 の4項目が揃った時点で完了 ──▼ 
                                   ▼  
	                   🖼 Bokrium に書籍プレビューを表示  
                                   ▼  
	                   ✅ 「本棚に追加」ボタンをクリック  
                                   │  
           ┌───────────────────────────────────────────────┐  
           │ すでに同じ書籍が登録されている場合は、重複登録を防止し │  
           │ ⚠️ フラッシュメッセージでユーザーに通知されます。     │  
           └───────────────────────────────────────────────┘  
                                   ▼  
                    📚 書籍情報を本棚に登録・表示！
	  </pre>
</details>	

### 楽天API移行メモ（2026年対応）
- Rakuten Books API は `openapi.rakuten.co.jp` を利用します。
- 必須環境変数: `RAKUTEN_APPLICATION_ID`, `RAKUTEN_ACCESS_KEY`
- 旧ドメイン・旧アプリ・旧APIバージョンの停止日は `2026-05-14`（移行対応期限は `2026-05-13`）です。

### Google Books API
- APIキー無し（匿名）だと1日あたりのクォータが枯渇しており常に429が返るため、`GOOGLE_BOOKS_API_KEY` の設定が必須です。
- 環境変数: `GOOGLE_BOOKS_API_KEY`（[Google Cloud Console](https://console.cloud.google.com/)でBooks APIを有効化しAPIキーを発行）
- 未設定の場合は匿名リクエストにフォールバックしますが、検索は失敗し続けます。
  
  
  <br><h3 align="center">📚👀 本棚</h3>
  
  | ビューと表示冊数を選べる本棚 |
  |-------------------------|
  | <p align="center">[<img src="https://i.gyazo.com/fb85667d739a8c62f3abab2a9703d247.png" alt="本棚一覧画像" width="100%">](https://gyazo.com/fb85667d739a8c62f3abab2a9703d247)</p> |
  | <p align="center">[<img src="https://i.gyazo.com/7a994cfc549125f3977c8f87e03daae5.png" alt="棚設定UI" width="100%">](https://gyazo.com/7a994cfc549125f3977c8f87e03daae5)</p> |
  | <p align="center">[<img src="https://i.gyazo.com/262949cb147fe5434171f211b7c5864d.gif" alt="本棚レイアウト切り替えGIF" width="100%">](https://gyazo.com/262949cb147fe5434171f211b7c5864d)</p> |
  | ユーザーは5種類の本棚レイアウト（棚・カード・背表紙・リスト・表形式）と表示冊数を自由に切り替えることができます。選択したレイアウトと冊数はセッションに保存され、次回以降も自分の好みに合わせた状態が維持されます。 |
  
  
  <details>
  <summary><strong>📦 本棚表示機能における責務分離構成</strong></summary>
  <pre>
  app/
  ├── controllers/      # 表示制御・状態更新を担うコントローラ群
  ├── queries/          # DBクエリロジックを集約し、N+1を防止
  ├── presenters/       # 表示用ロジックや初期値の定義を分離
  ├── views/            # Turbo・Pagy・Stimulusを組み合わせた本棚UIの土台
  │   └── books/        
  ├── components/       # ViewComponent による本棚の各表示レイアウト・UI部品
  │   └── books/        
  </pre>
  
  表示処理の責務を明確に分離しており、Controllerは状態処理、QueryはDBアクセス、Presenterは表示ロジック、ViewはHotwire[^2]によるUX、Componentは再利用可能なUI部品という役割に分けています。
  構造を保ちながらも、表示の拡張や保守がしやすい柔軟な設計を意識しています。
  
  </details>
   
  <br><h3 align="center">🔍 快適な検索と閲覧体験</h3>
  
  | オートコンプリート | 無限スクロール |
  |------------------|---------------------|
  | <p align="center"><a href="https://gyazo.com/087b7bf154e1baab02d44c3a45e787be"><img src="https://i.gyazo.com/087b7bf154e1baab02d44c3a45e787be.gif" width="250" alt="オートコンプリートGIF"></a></p> | <p align="center"><img src="https://github.com/user-attachments/assets/c08fc27c-0d02-4553-b4db-b8fe40b75b3e" width="250" alt="無限スクロール"></p> |
  | <p align="center">タイトルや著者名の一部を入力すると候補が表示。タイポや曖昧な記憶でも探しやすく、検索体験をスムーズに。</p> | <p align="center">Turbo + Pagy を用いた軽量な実装。表示冊数に応じて読み込み、美しく快適な本棚体験を。</p> |
  
   
  <br><h3 align="center">📝 メモ機能</h3>
  
  | 📝 本ごとにメモ・画像・タグをまとめて管理 |
  |-------------------------|
  | <p align="center">[<img src="https://i.gyazo.com/d1fe020ed89a02f13b27dea417abe1ab.gif" alt="本ごとのまとめ表示" width="100%">](https://gyazo.com/d1fe020ed89a02f13b27dea417abe1ab)</p> |
  | **読書メモ**には、**Markdown対応のTipTapエディタ**を採用。見たまま編集できる直感的なUI。さらに、タグ付けや書籍情報の編集、「読書中・読みたい・読了」といったステータスの設定にも対応。タグ付けはTurbo Streamによる非同期更新に対応しており、モーダルを閉じずに複数のタグを続けて選択できます。
  **通常表示**では、左上に拡大・縮小ボタン、右上に「非公開・リンク限定」から選べる共有設定メニューが表示されます。
  **モーダル表示**では、メモの文字数や作成日・更新日も確認できます。保存ボタンの自動制御や改行仕様にも細かく対応し、ストレスのない編集体験を提供しています。 |
  
   
  <br><h3 align="center">📓 手書きノート機能</h3>

  | 📓 Excalidrawによる自由描画ノート（1冊に複数枚・サムネイル一覧） |
  |-------------------------|
  | <!-- スクリーンショット/GIFをここに挿入 --> |
  | 本の詳細ページから、ペンアイコンをタップすると**Excalidraw**[^4]ベースの自由描画キャンバスが開き、手書きでノートを作成できます。1冊につき何枚でもノートを作成可能で、サムネイル一覧から一覧・追加・削除ができます。ノート内容は1.2秒のデバウンス後に自動保存され、ページ離脱時（画面遷移・タブ切り替え等）にも保存を取りこぼさないよう明示的にフラッシュ処理を行っています。保存後にはサムネイル画像を自動生成し、一覧表示に利用します。<br>iPad・スタイラスでの利用を主眼としており、スマートフォンでは閲覧専用モードで表示されます。 |

  <br><h3 align="center">🗺 読書戦略ボード</h3>

  | 📋 かんばん / 🗓 ロードマップ / 📃 リストの3ビューで読書進捗を管理 |
  |-------------------------|
  | <!-- スクリーンショット/GIFをここに挿入 --> |
  | 読書中の本について、**読了目標日・現在ページ・必要ペース（残りページ÷残り日数）**を可視化し、計画的な読書をサポートする専用ボード。用途に応じて3つのビューを切り替えられます。<br>**リスト**：読了目標日が近い順に並び、進捗バーとペースをカードで表示。<br>**かんばん**：「読みたい・読書中・読了」の3列をドラッグ&ドロップでステータス変更でき、列内での手動並び替え（ドロップ位置の保持）にも対応。<br>**ロードマップ**：開始日→読了目標日を時間軸バーで表示し、バーの中央をドラッグすると期間ごと移動、端をドラッグすると開始日・目標日を個別に伸縮できます。 |

  <br><h3 align="center">📝 ランダム通知機能</h3>
  
  | 💌 ランダムメモをLINE・メールで通知 |
  |-------------------------|
  | <p align="center">[<img src="https://i.gyazo.com/824716aad7a7d4a02f4e184eb7c3ee63.png" alt="メモ通知UIイメージ" width="100%">](https://gyazo.com/824716aad7a7d4a02f4e184eb7c3ee63)</p> |
  | Bokrium独自の機能として、登録済みの読書メモからランダムに1件を選び、LINEまたはメールでお届けします。「あの本、こんなこと書いてたな」と自然に思い出すことで、読書体験を日常に再接続し、知識の身体化を促します。ただ書き留めるだけで終わらせず、繰り返し触れることで定着させる仕組みを作りました。|
  
  
  <br><h3 align="center">🎁 支援機能</h3>
  
  | Stripeによる寄付・サポートに対応 |
  |-------------------------|
  | <p align="center">[<img src="https://i.gyazo.com/c0e217d7dd08a575e7f4587c4f2e17a6.png" alt="支援機能" width="100%">](https://i.gyazo.com/c0e217d7dd08a575e7f4587c4f2e17a6.png)</p> |
  | Bokriumの理念に共感いただけた方へ、**単発の寄付**や**月額サポート**というかたちで応援していただける仕組みを導入しています。<br>Stripe Checkout による安全な決済に対応し、支援の想いをかたちにできる場を設けています。 |

  <br><h3 align="center">📤 データエクスポート</h3>

  | 📑 蔵書・メモをCSVで一括エクスポート |
  |-------------------------|
  | <!-- スクリーンショット/GIFをここに挿入 --> |
  | マイページから、登録済みの本とメモをまとめてCSVでダウンロードできます。1冊1行の形式で、タイトル・著者・ISBN・出版社・ページ数・価格・ステータス・タグ・メモ内容（複数メモは結合）を出力し、自分の読書データをバックアップ・外部活用したい場合に利用できます。 |
  
  <br>
   
  ## 🛠 使用技術
  
  | カテゴリ       | 技術構成                                                                                                      |
  |----------------|---------------------------------------------------------------------------------------------------------------|
  | フロントエンド | Hotwire（Stimulus・Turbo） / React（TipTap専用） / Vite / TypeScript                                                |
  | バックエンド   | Ruby 4.0.10 / Ruby on Rails 8.1.4.1                                                                              |
  | データベース   | PostgreSQL（Supabase） / pg_search                                                                               |
  | インフラ       | Fly.io / Cloudflare（DNS管理・CDN、Viteビルドアセットの配信にCloudflare R2を使用）         |
  | 環境構築       | Docker                                                              |
  | CI/CD | GitHub Actions：PR時にGemfile非推奨チェック・RuboCop・Brakeman・RSpec（並列）・Trivy・Scorecard・OSV-Scanner・Hadolint・Semgrepを実行。mainでFly.ioへデプロイ、frontend変更時はViteアセットをR2へアップロード（CDN配信）。 |
  | 開発支援       | Bullet（N+1検出） / rack-mini-profiler |
  | 認証           | Devise（メールログイン）/ OmniAuth（LINEログイン対応）                |
  | 画像処理       | Active Storage / libvips / Cloudflare R2                                                            |
  | メモエディタ   | TipTap（Reactベース WYSIWYGエディタ）                                                                        |
  | 手書きノート   | Excalidraw[^4]（Reactベース 描画キャンバス、ページ専用entrypointで分離バンドル）                              |
  | 読書戦略ボード | SortableJS（かんばんのドラッグ&ドロップ）、Pointer Eventsによる自前実装（ロードマップのバードラッグ）        |
  | 通知機能       | LINE Messaging API、ActionMailer + cron-job.org（定期メモ通知）                                   |
  | 支援機能       | Stripe（寄付・マンスリーサポート）                                                                           |
  | データ出力     | CSVエクスポート（蔵書・メモを一括ダウンロード）                                                              |
  | 検索・UX       | 無限スクロール（Turbo + Pagy）、オートコンプリート（書籍タイトル・著者）、フィルター・ソート機能          |
  | その他         | Bootstrap / ViewComponent / Pagy                                 |
  
  <details>
  <summary><strong>🔒 セキュリティ対策</strong></summary>
  
  - Devise によるパスワードのハッシュ化（BCrypt）
  - メール確認・アカウントロック・パスワード再発行機能の導入
  - CSRF対策としてPOSTリクエストにトークン検証を適用（Rails標準）
  - XSS対策として `sanitize` メソッドを使用し、危険なHTMLの出力を防止
  - `Strong Parameters` により許可されたパラメータのみを受け付ける構成
  - ActiveRecord の`パラメータ化クエリ`で SQLインジェクションを防止
  - GitHub Actions に `Brakeman` を組み込み、CI/CD内で静的解析による継続的な脆弱性チェックを実施
  - GitHub `Dependabot` による脆弱性のある依存Gemの自動検出・通知を活用し、迅速なアップデート対応を実施
  - Github `Code scanning` を有効化し、セキュリティリスクやコードの問題を自動チェック
  - Github `Secret scanning` により、誤ってコミットされたトークンや鍵を即座に警告
  - Fly.ioのエッジネットワークと自動HTTPS対応により、アプリ全体の通信はTLSで暗号化
  - Cloudflare の `マネージドチャレンジ` をログイン・新規登録画面に適用し、Botや不正リクエストを事前ブロック
  - Cloudflare による DDoS・Bot検知・セキュリティヘッダー適用など、アプリ全体を保護するエッジレベルのセキュリティ機能を活用
  
  </details>
  <br>
  
  ## 📡 インフラ構成図
  [![インフラ構成図](https://i.gyazo.com/8e544dea5023280e7015b97213ee07fb.png)](https://gyazo.com/8e544dea5023280e7015b97213ee07fb)
  
  <details>
  <summary><strong>📡 インフラ構成の詳細</strong></summary>
   
  >#### アプリケーションには Ruby on Rails を採用
  
  Webアプリに必要な機能が揃ったフルスタックフレームワークであり、個人開発でも本番品質の構築がしやすいと感じたためです。
  「設定より規約」や「DRY原則」に基づく Rails Way の設計思想、フロントとバックエンドを統合的に扱える構造により、一貫性とスピードのある開発が可能でした。
  
  >#### インフラには Fly.io を採用
  
  東京リージョンにDockerごとデプロイでき、同価格帯の中でもマシン性能が高く、スケーリングも柔軟だったためです。
  コストを抑えつつ本番運用にも無理なく対応できる点が決め手となりました。
  
  >#### データベースは Supabase、ストレージは Cloudflare R2 を採用
  
  データベースには、PostgreSQL をベースとしたマネージドサービスである **[Supabase](https://supabase.com)** を採用しています。  
  Fly.io の日本リージョンと組み合わせることで、低レイテンシかつ安定したデータアクセスを実現できる点が大きな決め手でした。
  
  ストレージには当初 S3 を使用していましたが、転送量課金のない **Cloudflare R2** へ移行しました。  
  S3 互換 API によりスムーズな切り替えが可能で、Cloudflare CDN との統合による高速な配信も実現しています。
  
  >#### パフォーマンスと運用面の工夫
  
  画像アップロードは署名付きURLでRailsと分離し、セキュアかつ低負荷な構成に。静的アセットや画像はCloudflare CDN経由で高速配信しています。
  定期処理はcron-job.orgを用いた外部スケジューリングで対応し、CI/CDはGitHub Actionsで自動化。開発から本番反映までの流れを効率化しています。
  </details>
  
  <br>
  
  
  ## 🗂 データベース設計図（物理ERD / Rails前提）
  [![ER図](https://i.gyazo.com/539178a28c82efa0657ac8aaa2bd0ba6.png)](https://gyazo.com/539178a28c82efa0657ac8aaa2bd0ba6)
  
  <details>
  <summary><strong>🗂 テーブル設計の詳細</strong></summary>
   
  >#### Bokriumは、読書メモと本棚管理を中心とした構成です。
  
  `books`, `users`, `memos` を軸に、メモはユーザーと書籍に属する中間モデルとして設計。<br>
  共有範囲は `visibility`（enum）で制御し、リンク限定共有に対応。<br>
  タグは `user_tags` によってユーザーごとに管理し、`book_tag_assignments` により書籍と多対多の関係を構築。<br>
  画像は `images` テーブルで管理しており、1冊の本に対して複数枚のアップロードが可能です。各画像は Active Storage を通じて Cloudflare R2 に保存され、署名付きURLによる直接アップロードとCDN配信に対応。<br>
  通知機能は、`line_users` でLINE連携、`users.email_notification_enabled` でメール配信を制御。<br>
  支援機能としては、Stripe による単発寄付（`donations`）と継続支援（`monthly_supports`）を実装。<br>
  手書きノートは `handwritten_notes`（本・ユーザーに紐づき、シーンデータとサムネイルをActive Storageで管理）で1冊複数枚を実現。<br>
  読書戦略ボードは `books` テーブルの `started_on` / `target_finish_on` / `current_page` / `board_position` で開始日・目標日・進捗・かんばん内の並び順を管理。
  
  全体として、拡張性と役割の分離を重視し、成長や変更に強い構成を目指しました。
  
  
  >#### なぜ PostgreSQL なのか
  
  Bokrium では、読書メモや書籍情報を対象とした日本語の全文検索を重視しており、pg_search[^3] を活用できる PostgreSQL の全文検索機能は必須でした。  
  また、Rails との高い親和性に加え、安定した同時接続処理が求められる点からも、SQLite や MySQL ではなく PostgreSQL が最適と判断しました。
  
  本番環境では、これらの要件を満たしつつ、スケーラブルで開発体験に優れたマネージドデータベースとして **Supabase** を採用しています。  
  Fly.io の日本リージョンと組み合わせることで、低レイテンシかつ安定したデータアクセスを実現しています。
  
  無料枠の範囲内でも十分なパフォーマンスと信頼性が得られるため、コストパフォーマンスの面でも非常に優れた選択肢となっています。
  </details>

  <br>
  <br>
  
  [^1]: [ZXing（Zebra Crossing）](https://www.npmjs.com/package/@zxing/library) は、Java製のオープンソース1D/2Dバーコード処理ライブラリで、Web向けには `@zxing/library` パッケージが提供されています。**認識精度が高い**ことから、最終的にBokriumで採用しました。    
  
  [^2]: [Hotwire](https://github.com/hotwired) は “HTML over the wire” を略した名前で、Turbo（リンク遷移・部分更新）と Stimulus（UI制御）を組み合わせることで、サーバー側でHTMLを生成してクライアントへ送信する設計思想のことです。BokriumではこれをTurbo（部分更新）+ Stimulus（UI操作）で実現し、JavaScript中心のSPAに頼らず、  RailsのMVC構造を保ちながらもスムーズで動的なUXを提供しています。
  [^3]: [pg_search](https://github.com/Casecommons/pg_search) は、PostgreSQLの全文検索機能を活用できる Rails用の検索ライブラリです。`tsearch` や `trigram` を通じて、日本語検索にもある程度対応できます。
  [^4]: [Excalidraw](https://github.com/excalidraw/excalidraw) は、手描き風の見た目を持つオープンソースの描画・ホワイトボードライブラリです。Bokriumでは手書きノート機能専用のVite entrypointとして組み込み、他ページのバンドルサイズに影響させない構成にしています。


## ChatGPT / Dot 連携（MCP）

外部 MCP サーバーのセットアップ、対象プラン、OAuth と安全な削除の仕組みは [MCP 連携ドキュメント](doc/chatgpt_mcp.md) を参照してください。
