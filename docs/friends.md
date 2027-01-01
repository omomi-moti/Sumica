# フレンド機能

離れて暮らす友人と招待制の小さなグループを作り、掃除とごみ出しをねぎらい合う機能の設計。

**サーバーの土台（`/health` だけ）まで作った。なかまの機能はまだない。** 作る順番と今どこまで進んだかは [roadmap.md](roadmap.md)。公開するまで入り口を閉じておくので、それまでアプリは通信しない。作るときに設計から変わったら、このファイルを直す。画面の言葉（「なかま」など）は仮。

---

## 1. 何を作るか

### 使う流れ

1. 設定の「なかま」を開き、何が相手に見えるかを読んで、Apple でサインインする
2. 呼び名を決める
3. グループを作って8文字のコードを送る。または、もらったコードを入れて参加する
4. 掃除を「終わった」にするか、ごみを「出してきた」にすると、なかまの画面に24時間だけ出る
5. なかまを選んで、スタンプを1つ送る。相手には通知が届く（オンの人だけ）

サインインしない人には、いまと何も変わらない。**アプリは通信しない。**

### 守ること

- 出すのは良いことだけ。「まだ」「◯日していない」は、データとしても送らない
- 何もない人の横には何も書かない。休んでいる人、電波がない人、知らせない設定の人が見分けられない
- 回数・順位・連続日数・既読は出さない
- 掃除しただけでは、相手に通知しない。通知するのはスタンプだけ

### 決めたこと

| 決めたこと | 内容 | 理由 |
|---|---|---|
| 「状況」として何を見せるか | **「お掃除した」「ごみを出した」の2つだけ。24時間で消える。** 名前の横に猫の柄を出す。汚れ具合・場所・間取りは送らない | していない日を見せると責める形になる。「汚れ具合は見せない」とも合う |
| 指でこすって「掃除済み」にした分も知らせるか | **知らせない。** 掃除中の画面で「終わった」を押したときだけ | こするだけでスタンプがもらえると、「画面をなでるだけで報われない」（[spec.md](spec.md) §2.3）が崩れる |
| グループの大きさ | **1人1グループ、6人まで。招待できるのは作った人だけ** | 切り替えの画面が要らない。あとから増やすのは簡単で、減らすのは難しい |
| なかまの呼び名 | **本人が決めた10文字までの呼び名をサーバーに置く。** Apple の氏名とメールは受け取らない | 自分の端末だけに置くと、6人のうち誰が誰か分からず、通知にも名前を出せない |
| スタンプの種類と送れるとき | **「コップ1こ、どう？」のような、やわらかく誘う言葉を入れた4種類。いつでも送れて、同じ相手には1時間に1回** | 小さいこと1つを「どう？」と聞く形なら、責めずに誘える。自由な文章は送れない |
| スタンプの通知 | **はじめはオフで、参加したあとに聞く。3時間に1通まで。21時〜翌8時は音を鳴らさない** | 「朝に1通、夜に1通まで」の例外になる |
| サーバーとの通信をどの層に置くか | **`Data/`（Repository の1つとして）** | Store が使うので、`Shared/` に置くと依存が逆向きになる |
| サーバーが作る通知の文言 | **`server/src/copy.ts` に置き、`Copy.swift` の例外として `CLAUDE.md` に書く** | 呼び名を知っているのはサーバーだけ |
| 公開されない問い合わせ先 | **フォームを作る**（Google フォームの案） | いまの窓口は誰でも読める GitHub Issues だけ。通報や削除の相談を書けない |

---

## 2. 見せるものと、送るデータ

| データ | 送るか | 相手に見えるか |
|---|---|---|
| 「終わった」を押した時刻、「出してきた」の時刻 | 送る（知らせる設定がオンのとき） | 24時間だけ「お掃除しました」「ごみを出しました」。時刻は出さない |
| 呼び名、猫の柄 | 送る | 見える |
| 端末の宛先、休みが終わる時刻 | 通知がオンのときだけ | **見えない** |
| 場所の名前、汚れ具合、間取り、曜日、ごみの種類と日程 | **送らない** | — |
| 休む期間そのもの | **送らない** | —（留守だと分かるため） |
| 氏名、メール、連絡先、位置 | **受け取らない** | — |

送るのは「いまの状態」だけで、履歴ではない。何度送っても同じ結果になり、取り消しは null を送るだけで済む。

- サーバーは、未来の時刻を今に丸め、24時間より前の時刻は返さない
- アプリも24時間で消すので、古い写しを見ても残らない
- 時間を進めている間は送らない

---

## 3. サーバー

### なぜサーバーを置くか

- 知らせとスタンプは、ほかの人の端末に届けるもの。端末の中だけではできない
- 連打の制限と通知の間隔を端末に任せると、アプリを作り替えた人には効かない
- もう1つの目的は、サーバーの技術を学ぶこと（[spec.md](spec.md) §1.5 の「学習」と同じ扱い）
- 部屋とごみの記録は、これからも端末の中だけに置く

### なぜこの技術にしたか

選ぶときに見たのは、次の4つ。

1. サーバーの処理（認証、権限、連打の制限）を自分で書いて学べる
2. 今の規模なら無料で、サーバーの管理もいらない。使う人が増えても、作り直さずに広げられる
3. アプリに SDK を入れずに済む（アプリの依存ゼロを守る。[architecture.md](architecture.md) §2）
4. 部品が少ない

早く出すことは優先していない。それだけなら、認証もデータベースもそろっている Supabase や Firebase のほうが速い。

#### どこで動かすか: Cloudflare Workers

| 候補 | 判断 |
|---|---|
| **Cloudflare Workers** | **選んだ。** [サーバーの台数や更新を自分で管理せず](https://developers.cloudflare.com/workers/)、使う人が増えても同じコードのまま広がる。今の規模なら無料枠（下の「費用」）に収まり、使う人がいない日も止まらない。それでいて、処理は自分で書ける。ホームページと同じアカウントで始められるのは、おまけの利点 |
| Supabase | [Apple でのサインイン](https://supabase.com/docs/guides/auth/social-login/auth-apple)と Postgres が最初からそろい、作るのはいちばん速い。認証と権限を任せる分、学びたい所が減る。無料枠は[1週間使わないと止まる](https://supabase.com/pricing) |
| Firebase | サーバーの関数を公開するには、[従量課金のプラン](https://firebase.google.com/docs/functions/get-started)が要る。通知（FCM）は、[アプリに SDK を入れる](https://firebase.google.com/docs/cloud-messaging/ios/get-started)使い方が基本で、依存ゼロとぶつかる |
| CloudKit | ログインもサーバーも要らない。ただし自分の処理を置けないので、連打の制限と通知の間隔を端末に任せることになる |
| Node.js が動くサーバー（AWS Lambda など） | [HTTP/2 で送る機能](https://nodejs.org/api/http2.html)があり、APNs が求める条件を満たせる。受け口・データベース・権限を自分でつなぐ量が増える |

弱い点は、**APNs へ届くかが公式に約束されていない**こと（§8）。この構成でいちばん大きな弱点なので、ほかを作る前に確かめる。だめなら、送信だけを Node.js が動く場所に置く。もう1つ、使えるのは [Node.js の機能の一部](https://developers.cloudflare.com/workers/runtime-apis/nodejs/)なので、Node.js 向けのライブラリがそのまま動くとは限らない。たとえば `node:http2` は[読み込めるだけで、中身がない](https://developers.cloudflare.com/workers/runtime-apis/nodejs/#non-functional-stub-modules)ので、これで APNs へ送ることはできない。

**規模の見積もり。** 無料枠は1日10万回なので、1人が1日に20回通信しても、1日5,000人分になる（呼び出しの回数だけで見た目安）。超えたら[月5ドルからのプラン](https://developers.cloudflare.com/workers/platform/pricing/)に変えればよく、コードは変えない。大きくなったときの作り込みは、いまはしない。

#### データをどこに置くか: D1

| 候補 | 判断 |
|---|---|
| **D1** | **選んだ。** 利用者・グループ・参加は互いに関係のあるデータで、表に向く。「1人1グループ」は主キー、「6人まで」「1時間に1回」は条件を付けた SQL 1文で守れる |
| Workers KV | 書いた内容がほかの場所で見えるまで、[60秒以上かかることがある](https://developers.cloudflare.com/kv/concepts/how-kv-works/)。連打の制限と人数の上限には使えない |
| Durable Objects | 1か所で順番に処理するので連打の制限にも向き、[無料でも使える](https://developers.cloudflare.com/durable-objects/platform/pricing/)。強みは、つなぎっぱなしで同時に動く場面。なかまの様子は開いたときに読めば足りるので、部品を増やさない |
| 外の Postgres（[Hyperdrive](https://developers.cloudflare.com/hyperdrive/) でつなぐ） | できることは多いが、契約と管理がもう1つ増える。6人までのグループには大きすぎる |

弱い点は、途中で読んで考えてから書くトランザクションが使えないこと。[`BEGIN` などの文は断られる](https://developers.cloudflare.com/d1/sql-api/sql-statements/)。判断は1文の SQL に入れるか、`batch` にまとめる。条件を付けた1文にするのは、[D1 の文書も勧めている](https://developers.cloudflare.com/d1/sql-api/sql-statements/#transactions)やり方。

**大きくなったとき、先に詰まるのは Workers ではなく D1。** 1つのデータベースは[問い合わせを1つずつ順番に処理する](https://developers.cloudflare.com/d1/platform/limits/)。1回1ミリ秒なら毎秒1,000回が上限になる。今の規模では届かない。

#### 何で書くか

| 項目 | 選んだもの | 選ばなかったもの | 理由 |
|---|---|---|---|
| 言語 | TypeScript | Python、Rust、Swift | Workers が[公式に対応する言語](https://developers.cloudflare.com/workers/languages/)のうち、Hono と Drizzle が使えるのは TypeScript。Swift ならアプリと型を共有できるが、対応言語の一覧にない |
| 受け口 | [Hono](https://hono.dev/docs/) | 何も使わない、Next.js | 経路が十数本あり、ほとんどに同じトークンの確認が要る。自分で振り分けを書くと、その確認の漏れに気づきにくい。Web 標準の `Request` と `Response` の上で動き、サーバーを立てずに[テストできる](https://hono.dev/docs/guides/testing)。画面を持たないので、Next.js は要らない |
| 表の読み書き | [Drizzle](https://orm.drizzle.team/docs/overview) | 生の SQL、Prisma | 表の定義を TypeScript で1か所に書くと、型と[マイグレーションの SQL](https://orm.drizzle.team/docs/migrations) がそこから出る。書き方が SQL に近く、SQL を学ぶ妨げになりにくい。生の SQL だけだと、列名の間違いに動かすまで気づけない。Prisma も D1 で使えるが、独自の定義ファイルとコードの生成が要り、SQL から遠くなる |
| 認証 | 自分で書く | Supabase Auth、[Better Auth](https://better-auth.com/docs/introduction) などのライブラリ | 入り口が Apple だけなので、要るのは署名の確認とトークンの照合だけ。学びたい所でもある |
| テスト | Vitest と Cloudflare の[公式の仕組み](https://developers.cloudflare.com/workers/testing/vitest-integration/) | — | 手元で D1 を動かして、SQL の条件ごと確かめられる |

弱い点:

- アプリは Swift、サーバーは TypeScript なので、返事の形を2か所に書く。食い違いは、同じ見本の JSON を両方のテストで読んで見つける
- 認証を自分で書くと、間違いも自分で抱える。期限切れ・宛先違い・署名違い・使い回しを断るテストを必ず書く（[#70](https://github.com/omomi-moti/Sumica/issues/70)）

依存は Hono と Drizzle だけにする。JWT の署名と検証は、Workers に入っている WebCrypto で書く。

#### 見直すとき

| 起きたこと | 見直すこと |
|---|---|
| 通知が届かない（§8） | 送信だけを別の場所に置く |
| 1日の呼び出しが無料枠に近づく | 有料プランにする。作りは変えない |
| D1 の処理が追いつかなくなる | データベースを分ける。グループをまたぐデータが少ないので、グループごとに分けやすい |
| 同時に同じ画面を見て動く機能がほしくなる | Durable Objects を足す |

### 構成

できあがりの形。いまあるのは `index.ts`、`routes/health.ts`、`test/`、`wrangler.jsonc` だけ。

```
server/
├─ src/
│  ├─ index.ts          組み立て。本番か試験用かで使う鍵を分ける
│  ├─ routes/           HTTP の出入り。入力の確認、本人の確認、状態コード。今の時刻はここで1度だけ読む
│  ├─ usecases/         1操作1関数。だれに何を許すか、いつまで待たせるか
│  ├─ repositories/     D1 の読み書き（Drizzle）と、Apple のサインインの窓口
│  ├─ notifiers/        APNs
│  ├─ jwt.ts            ES256 の署名と検証。repositories と notifiers の両方が使う
│  └─ copy.ts           通知の文言
├─ migrations/          drizzle-kit が作る SQL
├─ test/
└─ wrangler.jsonc
```

- 向きは `routes` → `usecases` → `repositories` / `notifiers` の一方向
- `repositories` と `notifiers` は引数で渡す。DI の仕組みは入れない
- Worker は本番（`sumica-api`）と試験用（`sumica-api-dev`）の2つ。データベースも分ける。Debug ビルドは試験用、TestFlight と App Store は本番につなぐ
- 公開の方法はホームページと同じ（GitHub との接続で自動）にそろえる。表の変更を先に当ててから公開する
- URL は `sumica-api.omomi-moti.workers.dev`。Cloudflare は[本番には独自ドメインを勧めている](https://developers.cloudflare.com/workers/configuration/routing/workers-dev/)が、`workers.dev` は個人の作品向けとされているので、まずこれで始める。**一度公開したアプリが指すので、あとで変えても古い URL は残す**

### 表

時刻はすべて秒の整数。ID は UUID。

| 表 | 列 | 決まり |
|---|---|---|
| `users` | `id`、`apple_sub`（重複なし）、`nickname`、`cat`、`stamp_pushed_at`、`created_at` | メールと氏名は持たない |
| `devices` | `id`、`user_id`、`token_hash`（重複なし）、`push_token`（重複なし、空でよい）、`push_environment`、`push_paused_until`、`cleaned_at`、`took_out_at`、`last_used_at`、`created_at` | 1回のサインイン＝1台＝1行 |
| `groups` | `id`、`owner_id`、`invite_code`（重複なし、空でよい）、`invite_expires_at`、`created_at` | 名前は付けない |
| `memberships` | `user_id`（主キー）、`group_id`、`joined_at` | 主キーが「1人1グループ」を保証する |
| `stamps` | `from_user_id`＋`to_user_id`（主キー）、`kind`、`sent_at` | 組ごとに最新の1つだけ。履歴は残さない |
| `mutes` | `user_id`＋`muted_user_id`（主キー） | 「この人から受け取らない」 |
| `apns_tokens` | `environment`（主キー）、`jwt`、`issued_at` | APNs 用の署名を使い回すための1行。試験用と本番用で分かれる |

- **できごとを端末ごとに持つ理由。** 部屋の記録は端末ごとに別なので、iPad の「何もない」が iPhone の「掃除した」を消さないようにする。相手に見せるのは、いちばん新しい端末の値
- **通知のオフは `push_token` を空にすること。** オン・オフの列を別に作らないので、食い違わない
- 利用者を消すと、端末・参加・スタンプ・受け取らない設定も外部キーで一緒に消える（D1 は[外部キーを既定で守る](https://developers.cloudflare.com/d1/sql-api/foreign-keys/)）
- D1 では対話的なトランザクションを使わない。1文で済ませるか、`batch`（[全部成功か全部なしか](https://developers.cloudflare.com/d1/worker-api/d1-database/#batch)）を使う

### API

すべて `/v1`。`Authorization: Bearer <セッショントークン>` が要る。例外は2つで、サインイン（`POST /auth/apple`）と、Apple からの知らせ（`POST /apple/events`。代わりに Apple の署名を確かめる）。

| 方法と場所 | すること |
|---|---|
| `POST /auth/apple` | サインイン。セッショントークンを返す |
| `DELETE /session` | この端末だけサインアウト |
| `DELETE /account` | アカウント削除 |
| `POST /apple/events` | Apple からの知らせ（連携の解除、Apple アカウントの削除） |
| `PUT /profile` | 呼び名と猫の柄 |
| `POST /group` | 作る |
| `GET /group` | なかま、できごと、自分が受け取ったスタンプ、次に送れる時刻。画面はこの1回で足りる |
| `POST /group/join` | コードで参加 |
| `POST /group/invite` | コードを作り直す（作った人だけ）。前のコードは無効 |
| `DELETE /group/members/:id` | 自分なら抜ける。作った人なら外せる |
| `PUT /status` | できごと（`cleanedAt`・`tookOutAt`。なければ null） |
| `PUT /members/:id/stamp` | スタンプ |
| `PUT`・`DELETE /mutes/:id` | 受け取らない・戻す |
| `PUT`・`DELETE /push-token` | 通知のオン・オフ |

失敗は `{ "error": "stamp_too_soon", "retryAt": 1798800000 }` の形。401 はサインインし直し、403 は権限なし、404 は同じグループにいないか、招待コードが違うか切れている、409 は参加済みか満員、429 は早すぎる。

古い版のアプリは残り続けるので、`/v1` の項目は消さず、増やすだけにする。アプリは、知らないスタンプの種類を「スタンプ」とだけ出す。

### サインインの流れ

```mermaid
sequenceDiagram
    participant A as アプリ
    participant P as Apple
    participant S as サーバー
    A->>P: サインイン（氏名とメールは求めない。nonce のハッシュを渡す）
    P-->>A: 認可コード、identity token
    A->>S: 認可コード、identity token、nonce
    S->>S: 署名・発行元・宛先・期限・nonce を確かめる
    S->>P: 認可コードを交換
    P-->>S: id_token（sub が同じか確かめる）
    S->>S: 利用者を探すか作る。セッショントークンを作り、ハッシュだけ保存
    S-->>A: セッショントークン
    A->>A: Keychain に保存
```

- **セッショントークンはランダムな32バイト。** JWT にしないのは、サインアウトや削除をすぐ効かせるため。サーバーにはハッシュしか置かない
- 認可コードは1度しか使えないので、盗んだ identity token の使い回しを防げる
- **Apple の refresh token は保存しない。** 削除のときに、もう一度 Apple の画面を出して新しい認可コードをもらい、それで連携を解除する。預かる秘密が1つ減り、削除の本人確認も兼ねる。Apple の [TN3194](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple) は保存する方法を勧めているが、[認可コードから作ってもよい](https://developer.apple.com/documentation/signinwithapplerestapi/revoke-tokens)とされている
- 180日使わなかったセッショントークンは無効にする

### アカウント削除

1. アプリが「何が消えるか」を出して、Apple の画面で本人を確かめる
2. サーバーが Apple の連携を解除する（待つのは5秒まで）
3. グループから抜ける。作った人なら、いちばん早く入った人へ引き継ぐ。だれもいなければグループも消す。次の SQL を `batch` でまとめて流す。自分で抜けるときと、外されるときも同じ

```sql
DELETE FROM stamps WHERE from_user_id = :me OR to_user_id = :me;
DELETE FROM memberships WHERE user_id = :me;
DELETE FROM groups WHERE id = :group
  AND NOT EXISTS (SELECT 1 FROM memberships WHERE group_id = :group);
UPDATE groups SET owner_id = (
  SELECT user_id FROM memberships WHERE group_id = :group ORDER BY joined_at LIMIT 1)
WHERE id = :group AND owner_id = :me
```

4. 利用者を消す。関係する行もすべて消える
5. アプリはセッショントークンと手元の写しを消す。**部屋とごみの記録は残る**

2 が失敗しても 3〜4 は行い、Apple の設定画面から解除する方法を案内する（TN3194 の手順）。Apple の画面を閉じた人にも、解除なしで削除する道を残す。

消したデータも、D1 の復旧用の控えに[最大7日残る](https://developers.cloudflare.com/d1/reference/time-travel/)（無料プラン）。プライバシーポリシーに書く。

### 招待

- 見間違えにくい32種類の文字で8文字。24時間で切れる。24時間の間は、満員まで何人でも使える
- だれかを外したら、コードも作り直す
- 人数の確認と参加を1つの SQL で行い、同時に入っても6人を超えない

```sql
INSERT INTO memberships (user_id, group_id, joined_at)
SELECT :me, g.id, :now FROM groups g
WHERE g.invite_code = :code AND g.invite_expires_at > :now
  AND (SELECT count(*) FROM memberships WHERE group_id = g.id) < 6
```

変わった行が0なら、続けて読んで、コードが違うか切れている（404）か、満員（409）かを返す。2つめのグループに入ろうとすると、主キーが重なって失敗する。これも 409 を返す。画面で理由を言い分けられるよう、`error` の値は分ける。

### スタンプと連打の制限

種類（言葉は仮。絵と一緒に決める）:

| 使うとき | 言葉 |
|---|---|
| 誘う | コップ1こ、どう？ |
| 誘う | 一緒にひと拭き、どう？ |
| ねぎらう | おつかれさま、ゆっくりしてね |
| お返し | ありがとう、うれしい |

- 誘うスタンプは、**小さいこと1つを「どう？」と聞く形だけ**にする。「まだ」「そろそろ」「掃除して」は使わない。「床の服」のように、相手の部屋が散らかっている前提の言葉も避ける
- アプリの言葉は「です・ます」だが、スタンプは友だちからの言葉なので、くだけた調子にする

**送る側: 同じ相手には1時間に1回。** 権限の確認と制限を1つの SQL にまとめ、同時に何回押しても1回しか通らない。

```sql
INSERT INTO stamps (from_user_id, to_user_id, kind, sent_at)
SELECT :me, :to, :kind, :now
WHERE :me <> :to AND EXISTS (
  SELECT 1 FROM memberships a JOIN memberships b ON a.group_id = b.group_id
  WHERE a.user_id = :me AND b.user_id = :to)
ON CONFLICT (from_user_id, to_user_id)
DO UPDATE SET kind = excluded.kind, sent_at = excluded.sent_at
WHERE stamps.sent_at <= excluded.sent_at - 3600
```

変わった行が0なら、同じグループにいないか、早すぎるか。続けて読んで、404 か 429（次に送れる時刻つき）を返す。

**受け取る側: 通知は3時間に1通。** だれから何個届いても増えない。

```sql
UPDATE users SET stamp_pushed_at = :now
WHERE id = :to AND (stamp_pushed_at IS NULL OR stamp_pushed_at <= :now - 10800)
```

この2つと、参加・引き継ぎの SQL は、手元の SQLite で動かして確かめた（1時間以内の2回目、満員、期限切れ、部外者、自分宛ては、どれも0行）。D1 の上ではまだ動かしていない。

ほかに、1人あたり毎分60回の大まかな上限を Cloudflare の[回数制限](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/)でかける。こちらは拠点ごとの概算なので、連打の制限には使わない。無料プランで使えるかは未確認。

受け取ったスタンプは7日で消える。「受け取らない」にした相手には、そのことを伝えない（送れたように見える）。

### 通知（APNs）

送る条件は、`push_token` がある／休む期間でない／受け取らない相手でない／3時間たっている、のすべて。

- 21時〜翌8時（日本時間）は `interruption-level` を `passive` にし、音を付けない
- 本文は「◯◯さんから『コップ1こ、どう？』」のように、スタンプの言葉をそのまま出す。やわらかさが、アプリを開かなくても伝わるようにするため。相手や自分の掃除の様子は書かない（[審査の決まり 4.5.4](https://developer.apple.com/app-store/review/guidelines/#apple-sites-and-services) は、通知に私的な情報を載せることを禁じている）
- 送信は返事を返したあとに続ける（`waitUntil`）。送る人を待たせない
- 410 と `BadDeviceToken` なら宛先を消す。ほかの失敗は送り直さない。アプリを開けばスタンプは見える
- APNs 用の署名は[20分より短い間隔で作り直せない](https://developer.apple.com/documentation/usernotifications/establishing-a-token-based-connection-to-apns)。Worker は何か所でも動くので、40分使い回す分を D1 の1行に置く
- APNs の鍵は、試験用と本番用で分けて作る。いま作る鍵は、どちらか片方でしか使えない。Sumica の通知だけに使える鍵（topic-specific）にすると、漏れたときの被害が小さい

Workers から APNs へ届くかはまだ確かめていない（§8）。

### 毎日の片付け

1日1回の定期実行で消す: 24時間を過ぎたできごと、7日を過ぎたスタンプ、切れた招待コード、180日使っていない端末。

### 費用

無料プランの上限は、[1日10万回の呼び出し、1回10ミリ秒の計算](https://developers.cloudflare.com/workers/platform/limits/)、[D1 の読み500万行・書き10万行](https://developers.cloudflare.com/d1/platform/pricing/)。呼び出しの上限は、同じ Cloudflare アカウントのほかの Worker と合わせて数える。超えると止まるが、止まるのはなかまの画面だけ。

---

## 4. iOS アプリ

### 置き場所

| 層 | ファイル | 役割 |
|---|---|---|
| `Engine/` | `Friends.swift` | `Friend`・`FriendGroup`・`StampKind` の値型。24時間以内か、次にいつ送れるか |
| `Engine/` | `Tuning.swift` に足す | 24時間、1時間 |
| `Data/` | `FriendRepository.swift` | protocol と、`URLSession` で話す `RemoteFriendRepository` |
| `Data/` | `SessionKeychain.swift` | セッショントークンと Apple の利用者 ID |
| `Data/` | `FriendStore.swift` | グループの写し、まだ送れていないできごと、サインインしているか。写しは `UserDefaults` に JSON で1つ |
| `Shared/` | `PushRegistrar.swift` | `UIApplicationDelegate`。端末の宛先を受け取る |
| `Shared/` | `NotificationRouter`・`NotificationService`・`Copy` に足す | 行き先、オン・オフ、文言 |
| `Feature/Friends/` | `FriendsView.swift`・`FriendsViewModel.swift` | シート1枚。サインイン前・グループなし・グループありを出し分ける |

- **3つ目のタブにはしない。** 3D の場所が2つという前提（[architecture.md](architecture.md) §4）を変えずに済む
- 入り口は設定の1行。部屋の右上のボタンは、グループに入った人にだけ出す。1人で使う人の画面は変えない
- 新しいスタンプの印は、最後に見た時刻を端末に持って判定する。サーバーに既読は送らない
- 掃除は `CleaningViewModel` の「終わった」と「元に戻す」から、`FriendStore` を直接呼ぶ。`cleanedAt` からは判定しない。`cleanedAt` は、部屋を作る・場所を足す・指でこする・途中でやめる、でも今の時刻になるので、「掃除した」の合図に使えない。ごみは `takenOutAt` の最新から判定する
- `FriendStore` は `RoomStore` を知らない。つなぐのは `AppViewModel`

### 公開するまで入り口を閉じる

途中の版が App Store に出ても通信しないよう、`Tuning.isFriendsOpen` を `false` にしておく。手元では Scheme の引数で開ける（`-songMuted` と同じやり方）。最後の Issue で `true` にする。

### Keychain の注意

Keychain は、アプリを消しても残る。入れ直した人がサインイン済みに見えないよう、`UserDefaults` に目印がなければ、起動時にセッショントークンを消す。

---

## 5. 失敗したときと、電波がないとき

**決まり: なかまの機能が止まっても、部屋・掃除・ごみ・ローカル通知は何も変わらない。** サーバーの返事を待つ処理を、掃除の流れに入れない。

| 起きること | 動き |
|---|---|
| 掃除したが電波がない | 最新の状態を端末に残し、次にアプリを開いたときに送る。知らせは出さない。24時間を過ぎたら送らない |
| 掃除を取り消した | null を送る。届く前なら、送る内容が置き換わるだけ |
| なかまの画面を開いたが電波がない | 前の写しと「◯時ごろの様子です」を出す |
| スタンプを送ったが電波がない | 「送れませんでした」と出す。**ためておいて後から送ることはしない。** 何時間も遅れて届くと、意味が変わる |
| 送れたのに返事が届かなかった | もう一度押すと 429 が返る。アプリは「送りました」とみなす |
| 1時間たたずに押した | ボタンに「◯時ごろ、また送れます」と出し、押せなくする。端末の時計がずれていてもサーバーが止める |
| 通知のオフがサーバーに届かない | スイッチを元に戻し「変えられませんでした」と出す。オフになったように見せない |
| 端末の設定で通知が切れている | いまと同じ「設定アプリで通知を許可する」を出す |
| セッショントークンが無効（401） | サインイン前の画面に戻す。部屋には触れない |
| Apple 側で連携を切った | サーバーは Apple の知らせで削除する。アプリは次に開いたときにサインアウトする |
| グループから外された | 「グループに入っていません」の画面。だれが外したかは出さない |
| サーバーが止まった、無料枠を超えた | 電波がないときと同じ |
| 「最初からやり直す」を押した | できごとは取り消す。グループとサインインは残し、そのことを確認の文に書く |
| 「しばらく休む」にした | スタンプの通知も、休みが終わるまで止める |

読み直すのは、アプリを開いたとき（1分に1回まで）、なかまの画面を開いたとき、通知を押したとき。定期的に聞きに行くことはしない。

---

## 6. 守り方と審査

| 決まり | 対応 |
|---|---|
| [5.1.1(v)](https://developer.apple.com/support/offering-account-deletion-in-your-app/) アプリの中でアカウントを消せる | 「なかま」の画面の下 |
| 5.1.1(v) ログインなしで使える | なかま以外はそのまま使える |
| 4.5.4 通知は必須にしない | はじめはオフ |
| [1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content) 利用者が書く内容には、選別・通報・ブロック・連絡先 | 書けるのは呼び名だけ。10文字まで、改行と制御文字は不可。「受け取らない」「外す」「抜ける」「問い合わせ先」を用意する。**語句の選別なしで通るかは分からない** |
| 2.1 審査する人が試せる | 24時間で切れる招待コードでは足りない。審査の間だけ、D1 で期限を延ばしたコードを審査メモに書く |

- 記録（ログ）に、セッショントークン・宛先・`apple_sub`・呼び名・招待コードを出さない
- 鍵は Cloudflare の secret に手で入れる。リポジトリにも Issue にも書かない

---

## 7. テスト

- サーバー: Cloudflare の [Vitest 用の仕組み](https://developers.cloudflare.com/workers/testing/vitest-integration/)で、手元の D1 を使う。Apple と APNs は偽物に替える。とくに、連打・満員・引き継ぎ・削除で行が残らないこと・ほかのグループの人が見えないこと
- iOS: 既存と同じく、偽の Repository と止めた時計で `FriendStore` と `FriendsViewModel` を確かめる。とくに、掃除以外で知らせが出ないこと、サインイン前に通信しないこと
- CI: サーバー用の仕事を別に作り、`server/` が変わったときだけ走らせる
- 実機でしか分からないこと: 通知が届くか、削除のあと Apple の設定から Sumica が消えるか

---

## 8. まだ確かめていないこと

| 確かめること | いつ | だめだったとき |
|---|---|---|
| Workers から APNs へ届くか | [#69](https://github.com/omomi-moti/Sumica/issues/69) | 反復2へ進まず、別の送り方を決める |
| SQL が D1 の上でも同じに動くか（手元の SQLite では確かめた） | 使う Issue のテスト（[#71](https://github.com/omomi-moti/Sumica/issues/71)・[#77](https://github.com/omomi-moti/Sumica/issues/77)） | SQL を直す |
| Cloudflare の回数制限が無料プランで使えるか | [#77](https://github.com/omomi-moti/Sumica/issues/77) | 入れずに始める。連打の制限は D1 の SQL が守る |
| 新しい認可コードから作ったトークンで、Apple の連携をすべて解除できるか | [#74](https://github.com/omomi-moti/Sumica/issues/74)（実機） | refresh token を保存する形に変える |
| 呼び名の語句を選別しなくても、App Store の審査を通るか | 公開するとき（[#81](https://github.com/omomi-moti/Sumica/issues/81)） | 語句の選別を足す |
| 電気通信事業の届け出が要るか | 反復4の前（[#80](https://github.com/omomi-moti/Sumica/issues/80)） | 届け出てから公開する |

### 通知が届くか

**いちばん大きな危険: Workers から APNs へ届くかは、公式に約束されていない。**

- APNs は HTTP/2 しか受け付けない。Workers の `fetch` がどの版で送るかは、Cloudflare の文書に書かれていない
- Cloudflare の開発者は「手元の workerd は HTTP/2 に対応していないが、本番では途中で HTTP/2 になるらしい」と[答えている](https://github.com/cloudflare/workerd/issues/4841)。公開した Worker から APNs の返事が来たという[報告](https://github.com/BibliothecaDAO/eternum/pull/5215)もある
- 一方、同じ場所に「公開した Worker の**定期実行**からは失敗した」という報告がある（2026-12-01）
- そこで反復1で先に確かめる。送るのは HTTP の処理の続きからにして、定期実行からは送らない。**手元の `wrangler dev` では試せない**ので、試験用の Worker に置いて試す
- 届かなければ、反復2へ進まずに相談する。候補は、HTTP/2 を話せる別の場所に送信だけを置くか、Cloudflare の有料プランのコンテナ

結果は、ここに書き足す。

### 届け出が要るか

総務省の[参入マニュアル](https://www.soumu.go.jp/main_content/000477428.pdf)は、特定の利用者だけに閉じたチャットも、サービスの一部として付けたメッセージの機能も「登録又は届出が必要」とする（28ページの事例）。一方で、無償や原価だけの提供は「電気通信事業を営む」に含まれないともある（4ページ）。Sumica は無料で広告もないので不要の可能性があるが、ここでは判断しない。総合通信局に確かめる。

---

## 9. 見送ったもの

| 見送ったもの | 理由 |
|---|---|
| 部屋の見た目・汚れ具合を見せる | していないことまで見えて、責める形になる |
| ごみの分担、同じ家の人との共有 | 見える範囲も書き換えてよい範囲も違う。別の関係として [#10](https://github.com/omomi-moti/Sumica/issues/10) で考える |
| 自由な文章 | 通報や語句の選別が要り、責める言葉も送れてしまう |
| 掃除した人にだけスタンプを送れる形 | 送れない人は掃除していない、と分かってしまう |
| 複数のグループ、グループの名前 | 切り替えの画面が要る |
| つつくと部屋の猫が反応する | 先に通信と通知を確かめる。足すとしてもアプリだけで済む |
| ウィジェットへの表示 | まず画面で使ってみる |
| リンクを押すだけの参加（ユニバーサルリンク） | ホームページにチーム ID を載せることになり、「公開リポジトリにチーム ID を書かない」とぶつかる |

技術の候補を見送った理由は §3 にある。
