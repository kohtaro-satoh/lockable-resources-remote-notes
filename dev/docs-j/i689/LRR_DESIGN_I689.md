# #689 設計（remote の updateLock：`POST /lease/{lockId}/update`）

> 起点: [jenkinsci/lockable-resources-plugin#689](https://github.com/jenkinsci/lockable-resources-plugin/issues/689)
> （pipeline からリソースを offline / reserve / steal したい）と、[#1114](https://github.com/jenkinsci/lockable-resources-plugin/pull/1114)
> （`updateLock(disabledCause:)`、2026-11-12 マージ）
> ブランチ: `feature/689-remote-update-lock`（コミット `e74b033b`、`upstream/master` `f79dbf95` の上の 1 コミット）
> 結果: [LRR_RESULT_I689.md](LRR_RESULT_I689.md)
> PR: [jenkinsci/lockable-resources-plugin#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)
> 位置づけ: #1025（remote lock）の Phase 1 完了後の追加機能。#1025 のマイルストーンには属さない。

## 1. 目的

### 1.1 ユースケース

`lock()` の closure の中で例外を捕まえたとき、そのリソースを隔離したい。テストが落ちたボードは壊れているかも
しれないので、メンテナが確認するまで次のビルドに渡したくない。これまでは `steal()` を直接呼んで、メンテナに
UI から Unreserve させる運用で代用していた。

### 1.2 ローカルは #1114 で足りる

#1114 の `updateLock(disabledCause:)` で、この隔離は隙間なくできる。

- 保持中に disable しても、ビルドはリソースを持ったまま（`setDisabledCause` の仕様）
- 解放後、リソースは free だが disabled。待機中のビルドにも、disable の時点ですでにキューにいたビルドにも
  渡らない。disabled なリソースは選択時（`areAllAvailable`）と取得時（`lock()` → `getCauses`）の
  2 か所で弾かれる
- 解除は UI の *Enable* ボタンか `updateLock(disabledCause: null)`

そのため steal のステップは作らず、disable に乗る（2026-12-02 判断）。

### 1.3 remote では足りない

`updateLock` はローカルのリソースしか触れない。remote の `lock(serverId:)` で保持しているリソースは
サーバー側にあるので、クライアントの `updateLock` は届かない。delegated mode（Forced server ID）では、
パイプラインからローカルのリソースにすら届かない。

## 2. 方針: 等価透過

remote の `updateLock` は、ローカルの `updateLock` と**同じオプションを同じ意味で**受け、サーバーは**ローカルの
ステップと同じコード**でそれを実行する。enable（`disabledCause: null`）も含めて全オプションを通す。

### 2.1 権限: 資源のページで同じ変更をするときの権限を見る

プラグインの権限を確かめているのは、資源のページとその HTTP エンドポイント（remote API を含む）だけで、
どのステップも確かめない。ローカルの `updateLock` にも実行時の権限チェックはない。

remote の要求は HTTP で、クライアントが API トークンで認証したサーバー上のユーザーとして届く。ページの操作と
同じくユーザーが付いているので、サーバーはページと同じ規則で確かめられる。そこで、`RemoteUse` と lockId
（持ち主の証明）に加えて、**資源のページで同じ変更をするときの権限**をオプションごとに求める。

| オプション | 権限 |
|---|---|
| `disabledCause` | Disable（新設） |
| `setLabels` / `addLabels` / `removeLabels` / `createResource` / `deleteResource` | Configure |
| `setNote` | Reserve |

- 取得と解放は、その要求自身のロックを取って返すだけで、ローカルの `lock()` と同じく権限は要らない。
  `RemoteUse` だけのまま
- `updateLock` は資源そのものを変え、その変更はロックより長く残る。そのため取得・解放とは分けて扱う
- **Disable は新設**。資源を使えなくして戻すのは、作成やラベルの変更（Configure）より、Reserve / Steal / Unlock に
  近い運用の操作。Configure で済ませると、クライアントのトークンに Configure を渡すことになる。そのトークンでは、
  資源のページの HTTP エンドポイントから、公開していない資源も含めて作成・編集・削除ができてしまう
- Configure を持てば Disable も含まれる（それまで disable できた人は引き続きできる）。資源のページの
  Disable / Enable もこの権限で確かめる
- 足りなければ、ロックを見る前に 403 `MISSING_PERMISSION` で断る。権限のない要求に、ロックのことを漏らさない
- オプションの意味と、実行するコードは変えない（等価透過、#1025）。ステップの DSL もそのまま
- 権限はサーバー上のユーザーにつく。クライアントごとに変えたいときは、クライアントごとにユーザーを分ける

経緯: 初版（`e74b033b`）は、「ローカルの `updateLock` は書き手を信頼している（性善説）。remote だけ独自に絞るのは
筋が違う」として `RemoteUse` だけにしていた（2026-12-02 ユーザー判断）。レビューで vidhumahajan から「RemoteUse
だけで、ページでは Configure が要る disable ができる」と指摘され、Martin の「Remote && configure」の提案を受けて
上の形にした（2026-12-04 ユーザー判断、PR にコメント）。新しい区分を作ったのではなく、ページと同じ規則をそのまま
当てているので、「remote だけ独自に絞らない」は保っている。

### 2.2 除外するのは「サーバーにリソースを作らない」に触れるものだけ

remote には「remote の要求はサーバーにリソースを作らない（ephemeral を作らない）」という原則がある（M1E）。
`updateLock` の操作のうち、これに触れるものだけを除く。

実装では、更新できるリソースを**そのロックが保持しているリソース**に限る。これで作成は構造上起きない。

- `createResource`: 保持中のリソースは存在するので何もしない。ローカルで既存のリソースに対するのと同じ
- 保持していないリソースの名前: 拒否（作らないし、ほかのリソースにも触れない）
- `deleteResource`: ローカルでもロック中のリソースは削除できないのと同じ理由で拒否される。remote 用の
  特別な規則ではない

## 3. サーバー: `POST /lockable-resources/remote/v1/lease/{lockId}/update`

### 3.1 なぜこの形か

- **lease の下に置く**。持ち主の証明は lockId で、release（`/lease/{lockId}/release`）と同じ。
- **v1 のまま追加する**。既存のエンドポイントは何も変えない追加だけなので、版を上げる理由がない。古い
  サーバーはこのパスを知らず、`errorCode` なしの素の 404 を返すので、クライアントはそれで見分けられる。
- **updateLock 専用の endpoint にする**。#1114 の `updateLock` が今後 steal や reserve に広がっても、
  フィールドを足すだけで同じ endpoint に乗る。

### 3.2 リクエスト

本文は `updateLock` ステップのオプションそのもの（名前も意味も同じ）。

| フィールド | 型 | 必須 | 意味 |
|---|---|---|---|
| `resource` | string | ○ | そのロックが保持しているリソースの名前 |
| `disabledCause` | string / `null` | | その cause で disable。`null` か空白で enable |
| `setNote` | string | | メモを置き換える |
| `setLabels` | string | | ラベルを置き換える（空白区切り）。`addLabels` / `removeLabels` と併用不可 |
| `addLabels` | string | | ラベルを足す |
| `removeLabels` | string | | ラベルを外す |
| `createResource` | boolean | | ステップと同じ。保持中のリソースには何もしない |
| `deleteResource` | boolean | | ステップと同じ。ロック中なので拒否される |

- **不在は「指定なし」**。`null` と不在を区別するのは `disabledCause` だけで、`null` は enable、不在は
  そのまま。ステップの `disabledCause: null` と「`disabledCause` を書かない」の違いと同じ。
- **型は厳密に見る**。真偽値でない `createResource` や、文字列でないテキストは、別の値として読まずに拒否する
  （#1077 の A7 の教訓: 解釈できない値を既定値に落とさない）。
- **知らないフィールドは拒否する**（無視しない）。打ち間違いが黙って捨てられると、変えたつもりの変更が
  起きていないことに気づけない。

### 3.3 処理

1. `RemoteUse` 権限、remote API 有効、本文（1 MiB 上限、JSON）、フィールド名、`resource` の順に確認する
2. 本文から `UpdateLockStep` を setter で組み立てる。setter が意味づけ（空白は指定なし、空白の
   `disabledCause` は enable）をそのまま担う
3. `UpdateLockStep.validate()` で、オプションの組み合わせをステップと同じ規則で確かめる
4. オプションごとの権限（§2.1）を確かめる。足りなければ 403 `MISSING_PERMISSION`。ロックを見る前に行う
5. `RemoteLockManager.updateHeldResource(lockId, step)` を `syncResources` の中で実行する
   - ロックが ACQUIRED か STALE であること（release と同じ。STALE は状態不明なだけで、持ち主の lockId 付きの
     要求は受ける）
   - そのロックがリソースを保持していること（記録上の名前と、リソース側の `remoteLockedBy` の両方）
   - `disabledCause` には `[remote: <clientId>] ` を前に付ける（clientId が無ければ `[remote] `）。どの
     クライアントが disable したかを、サーバーのページで示すため
   - `UpdateLockStepExecution.apply(step, lrm, null)` を呼ぶ。ローカルのステップの `start()` も同じ `apply()`
     を通る

確認と変更が release と同じモニターの中で行われるので、その間に release が割り込むことはない。

### 3.4 応答

成功は `204 No Content`。

| HTTP | errorCode | 意味 |
|---|---|---|
| 400 | `INVALID_JSON` | 本文が JSON でない |
| 400 | `UNSUPPORTED_FIELD` | `updateLock` に無いフィールドがある（メッセージに名前を出す） |
| 400 | `MISSING_RESOURCE` | `resource` が無いか空白 |
| 400 | `INVALID_FIELD_VALUE` | 型の違う値 |
| 400 | `INVALID_REQUEST` | ステップの規則で組み合わせられないオプション（`validate()` の拒否） |
| 403 | `REMOTE_API_DISABLED` | remote API が無効 |
| 403 | `MISSING_PERMISSION` | オプションに要る権限が無い（メッセージに `Lockable Resources/Disable (disabledCause)` のように出す）。何も変えない |
| 404 | `RESOURCE_NOT_HELD` | ロックは有効だが、そのリソースを保持していない |
| 409 | `UPDATE_REJECTED` | ステップでも同じ理由で失敗する（ロック中のリソースの `deleteResource` など） |
| 410 | `LOCK_NOT_FOUND` | ロックが未知、まだキューにいる、またはもう終わっている |
| 413 | `PAYLOAD_TOO_LARGE` | 本文が 1 MiB を超える |

## 4. クライアント: `updateLock(serverId:)`

### 4.1 行き先は `serverId` か Forced server ID だけ

`UpdateLockStep` に `serverId` を足す。行き先の決め方は `lock()` と同じ（`RemoteLockRouting`）。

- `serverId` を書けば、そのサーバーへ送る
- Forced server ID（delegated mode）があれば、`serverId` の有無にかかわらずそのサーバーへ送る。
  delegated mode ではパイプラインからローカルのリソースに届かないので、`updateLock` も `lock()` に合わせる。
  `serverId` と Forced server ID が違えば Forced server ID が勝ち、INFO ログを出す（`lock()` と同じ）
- どちらも無ければ、これまでどおりローカル

**外側の `lock()` から `serverId` を推定しない**（2026-12-02 ユーザー判断）。remote 側に判断ロジックを入れない
「透過」の思想。推定すると、同じ名前のリソースを 2 台のサーバーで保持しているときに、どちらへ行くかが
書いた人に見えなくなる。

### 4.2 どのロックで送るか

送るには lockId が要る。同じビルドが同じサーバーで ACQUIRED にしているロックを `RemoteClientRegistry` から
探す。

- リソース名が分かっていて一致するロックを先に、名前が分からないロック（再開したビルド、古いサーバー）を
  後にする
- サーバーが 404 `RESOURCE_NOT_HELD` を返したら次の候補へ。名前が分からないときは、どのロックが保持して
  いるかをサーバーが答える
- 候補が無ければ送らずに失敗する（「このビルドはサーバー X で [r] を保持していない」）。`createResource` が
  付いていれば「remote の updateLock はリソースを作らない」を添える

### 4.3 送る前と送り方

- 送る前に `step.validate()` でステップの規則を確かめる（サーバーでも同じ確認をする）
- 指定されたオプションだけを送る。`disabledCause: null` は JSON の `null` として送り、enable の意味を保つ
- HTTP 呼び出しなので `SynchronousNonBlockingStepExecution`（プールのスレッド）で実行する

### 4.4 失敗はステップを失敗させる（fail-closed）

remote の `lock()` と同じく、行われなかった変更が行われたように見えることはない。

| 応答 | ステップのエラー |
|---|---|
| 404（`errorCode` なし） | サーバーがこの機能を持たない（プラグインが古い）。プラグインの更新を促す |
| 410 | サーバー上のロックがもう有効でない。リソースは更新されていない |
| 404 `RESOURCE_NOT_HELD`（全候補） | このビルドはそのサーバーでそのリソースを保持していない |
| その他 | サーバーのメッセージをそのまま |

成功したときはコンソールに `Resource [r] disabled on server [s]: <cause>` / `enabled on server [s].` /
`updated on server [s].` を出す。

## 5. 既存コードへの変更を最小にする

upstream のレビューでは、既存ファイルの差分は回帰のリスクとして読まれる。ロジックの移動や「念のため」の
既存 API 分割はしない（2026-12-02 ユーザー指示）。

| 既存ファイル | 差分 | 内容 |
|---|---|---|
| `UpdateLockStepExecution.java` | +26 / -5 | `public static apply()`（`@Restricted(NoExternalUse)`）を追加し、`start()` の delete / update の振り分けを `apply()` に置き換え。`handle*` は private のまま中身は無変更 |
| `UpdateLockStep.java` | +22 / 0 | `serverId` と、`start()` での remote への振り分け |
| `remote/RemoteLockRouting.java` | +32 / 0 | `String` の `serverId` を受ける `isRemoteRequest` / `effectiveServerId` |
| `remote/RemoteLockManager.java` | +67 / 0 | `updateHeldResource` と `UpdateResult` |
| `remote/RemoteApiClient.java` | +24 / 0 | `updateLease` |
| `actions/RemoteApiV1Action.java` | +163 / -2 | `doUpdate` とフィールドの読み取り |
| `LockableResourcesManager.java` | 0 | 変更なし |

- サーバー側の更新内容の入れ物には、既存の `UpdateLockStep` をそのまま使う。新しい POJO は作らない
- `apply()` は `new UpdateLockStepExecution(step, null)` の private な `handle*` を同じクラスの中から呼ぶ。
  `handle*` はステップしか使わず、パイプラインの context を使わないので、context なしで足りる
- 途中で `LockableResourcesManager.setDisabledCause` を分割したが撤回した。`refreshQueue()` →
  `scheduleQueueMaintenance()` は `Queue.scheduleMaintenance()` の非同期の予約で、`syncResources` の中から
  呼んでも問題がなく、既存のローカル経路も同じ形だった

## 6. 含まない

- **ロックが保持していないリソースの更新**（ほかのビルドが保持しているもの、誰も保持していない公開
  リソース）。ローカルの `updateLock` は保持中以外のリソースも操作できるので等価からは外れるが、lockId で
  持ち主を証明する今の形では表せない。未決
- **steal / reserve**（#689 の本来の要望）。#1114 の `updateLock` に入れば、3.1 のとおりフィールドを足して
  同じ endpoint に乗せる
- **`serverId` の推定**（4.1）
- **API の版上げ**（3.1）

## 7. テスト方針

- **ユニット（PR に載る層）**
  - `RemoteLockManagerTest`: 保持者の disable / enable、STALE でも更新できる、待機中のビルドに渡らない、
    作らない、削除の拒否、保持していないリソースの拒否、複数保持のうち指定したものだけ
  - `RemoteApiV1ActionTest`: 契約（status と errorCode の対）、`disabledCause` の `null` と不在、
    ほかのオプションがステップと同じに効く、知らないフィールドの拒否
  - `UpdateLockStepRemoteTest`: クライアントのステップ。送る内容、ステップの規則の事前確認、候補ロックの探し方、
    古いサーバー・終わったロック・拒否の扱い、Forced server ID、サーバー 2 台への振り分け、ループバック
    （同じ Jenkins をサーバーにして、remote の更新がローカルの同じ更新と同じ結果になること、待機中のビルドに
    渡らないこと）
  - 等価性は既定値・未指定・空を必ず突く（`disabledCause` の `null` / 不在 / 空白）
- **E2E**: S23 `remote-update-lock-multi-server`（[E2E_TEST_SPECIFICATION.md](../E2E_TEST_SPECIFICATION.md)）。同名のリソースを持つ 3 台で、
  更新が `serverId` のサーバーにだけ届くこと

## 更新履歴

| 日付 | 内容 |
|---|---|
| 2026-12-03 | 初版（実装 `e74b033b` の時点の設計を記録） |
| 2026-12-07 | §2.1 を「権限で絞らない」から「資源のページで同じ変更をするときの権限を見る」に差し替え（Disable 権限を新設）。§3.3・§3.4 も合わせて更新。実装 `5359533b` |
