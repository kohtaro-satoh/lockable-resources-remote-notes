# #689 結果（remote の updateLock：`POST /lease/{lockId}/update`）

> 設計: [LRR_DESIGN_I689.md](LRR_DESIGN_I689.md)
> ブランチ: `feature/689-remote-update-lock`（`upstream/master` `df4bf07c` の上の 2 コミット。`34a7e31a` は
> `e74b033b` を、#1177 との衝突を解消して載せ直したもの（中身は同じ）。`39db7b27` は権限の追加 `5359533b` を、
> #1142 との衝突を解消して載せ直したもの（`5ff44a32`）を、さらに #1177 の上へ載せ直したもの）
> PR: [jenkinsci/lockable-resources-plugin#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)

## 概要

`lock(serverId:)` で保持しているリソースを、同じ `serverId` を付けた `updateLock` でサーバー上で変えられるように
した。典型は、`lock()` の closure の中で例外を捕まえて、壊れたかもしれないリソースを disable してから解放する
使い方。リソースは解放後も disabled のままで、メンテナが enable するまでどのビルドにも渡らない。

サーバーは `POST /lease/{lockId}/update` で `updateLock` のオプションをそのまま受け、ローカルのステップと同じ
コード（`UpdateLockStepExecution.apply()`）で実行する（等価透過）。更新できるのはそのロックが保持している
リソースだけなので、remote の要求がサーバーにリソースを作ることはない。

サーバーは、`RemoteUse` に加えて、資源のページで同じ変更をするときの権限をオプションごとに求める。disable /
enable には新設の Disable（Configure を持てば含まれる）、ラベル・作成・削除には Configure、メモには Reserve。
これはレビューを受けて 2 つ目のコミットで足した（「権限の追加」の節）。

## 差分（plugin、コミット `e74b033b`）

| 種類 | ファイル | 行 |
|---|---|---|
| 新規 | `RemoteUpdateLockStepExecution.java` | +175 |
| 既存 | `UpdateLockStepExecution.java` | +26 / -5 |
| 既存 | `UpdateLockStep.java` | +22 |
| 既存 | `actions/RemoteApiV1Action.java` | +163 / -2 |
| 既存 | `remote/RemoteLockManager.java` | +67 |
| 既存 | `remote/RemoteLockRouting.java` | +32 |
| 既存 | `remote/RemoteApiClient.java` | +24 |
| 既存 | `LockableResourcesManager.java` | 0（変更なし） |
| リソース | `Messages.properties`（エラー 4 件）、`UpdateLockStep/config.jelly`・`config.properties`（Server ID 欄）、`help-serverId.html`（新規）、`help-disabledCause.html`（追記） | +32 |
| 文書 | `README.md`（「Updating a resource you hold on a server」節）、`src/doc/examples/remote-api-curl.md`（使用例とリファレンス） | +112 |
| テスト | `UpdateLockStepRemoteTest`（新規 13 本）、`RemoteApiV1ActionTest`（+8 本）、`RemoteLockManagerTest`（+12 本）、`RemoteServerFixture`（update の記録と応答の差し替え、lockId の指定） | +1029 / -16 |

合計 18 ファイル / +1682・-23。追加したテストメソッドは 33 本。

## 検証

`e74b033b` での検証。すべて `--debug` なし（plugin・notes ともコミット済みの状態から再現できるレポート）。
mvn verify・E2E・Windows の単体テストのレポートは最新の `39db7b27` の分に入れ替えたので、この表の 3 つは git の履歴にある。load とカバレッジは
notes `d5eb8e1`、UI capture は撮影を足した `1eeecdb`、Windows の単体テストは `ed5a426` で回した。

| 検証 | 結果 | レポート |
|---|---|---|
| `run-mvn-verify.sh`（CI と同じ `mvn clean install`、in-place） | **BUILD SUCCESS**。711 件・失敗 0・エラー 0・スキップ 1（既知の `LockStepInversePrecedenceTest`）。35 分 | `dev/reports/20261203073804-mvn-verify.md` |
| `run-e2e.sh`（全件） | **33/33 PASS**（function 21 / data 4 / time 6 / scale 2）。新規 S23 は 23 チェックポイントすべて PASS | `dev/reports/20261203071123-e2e-test.md` |
| `run-load.sh --preset stress`（4×50=200 ジョブ） | 179 SUCCESS / 21 FAILURE。失敗はすべて待ち時間切れで安全側に倒れた `LOCK_WAIT_TIMEOUT`。**重なり 0・HUNG 0** | `dev/reports/20261203095829-load-test-stress.md` |
| `run-load.sh --preset timeout-race` | 99 SUCCESS / 101 FAILURE。失敗はすべて `LOCK_WAIT_TIMEOUT`（この preset は期限切れを大量に起こすのが目的）。**重なり 0・HUNG 0** | `dev/reports/20261203101041-load-test-timeout-race.md` |
| カバレッジ（ユニット・E2E・load の 3 層と和） | remote 関連の行 / 分岐: ユニット 91.6% / 79.2%、E2E 81.3% / 60.1%、load 47.2% / 27.7%、**和 93.9% / 82.7%**。未到達の remote クラスなし | `dev/reports/20261203113826-coverage-union.md` ほか |
| UI capture（upstream `f79dbf95` と `e74b033b`、9 組） | 既存の 7 画面は**変化なし**（5 組がバイト単位で同一、2 組はフォント描画の揺れだけ）。#689 の 2 画面（`updateLock` の Server ID 欄、クライアントから disabled にした資源のサーバー側の表示）を撮影 | `dev/reports/20261203151206-ui-capture.md` |
| Windows コンテナでの単体テスト（`run-test.ps1 -Test '*Test'`、Windows Server 2022・JDK 21、`-Penable-jacoco -DforkCount=1C`） | **PASS**。711 件・失敗 0・エラー 0・スキップ 1（verify と同じ `LockStepInversePrecedenceTest`）。新規の `UpdateLockStepRemoteTest` 13 本を含む。#1077 の CI で windows-21 だけ落ちた `testReserveOverRestart` も通過。20 分 | `dev/reports/20261203154212-windows-unittest.md` |

- load の stress は失敗数が回ごとに揺れる（8 月の `111a767` で 10、今回の計装付きの回で 12）。資源を借りに行く
  サーバーをランダムに選ぶため。正しさの判定は失敗数ではなく、サーバー自身の監査ログから見た重なりと HUNG で行う
- load はロックと解放の経路に負荷をかけるもので、`updateLock` は呼ばない。#689 の変更が既存の経路を壊して
  いないことの確認にあたる
- #689 のクラスの到達（3 層の和、行）: `RemoteUpdateLockStepExecution` 71/72、`RemoteApiV1Action` 49/51、
  `RemoteLockManager` 109/111、`UpdateLockStepExecution` 79/83
- カバレッジのユニット層（`mvn -P enable-jacoco clean verify`）も 711 件・失敗 0、計装付きの E2E も 33/33 PASS。
  計装付きで回した E2E と load のレポートは、8 月と同じく残していない（計装が時間を歪めるため）
- UI capture には #689 の撮影を 2 つ足した（notes `1eeecdb`）。スニペット生成の `updateLock` に Server ID 欄が
  増え、生成されるスクリプトに `serverId: 'hw-lab'` が入る。クライアントの pipeline が保持中の `hw-rig-02` を
  disabled にすると、サーバーの資源表に DISABLED と理由 `[remote: jenkins-a] rig did not power on` が出る
- 同じ pipeline を #689 前の upstream で動かすと、`serverId` は「Unknown parameter」の WARNING だけで捨てられ、
  `updateLock` はクライアント自身で実行された（今回は同名の資源が無く FAILURE）。同名のローカル資源があれば、
  警告だけでそちらを disabled にしていたことになる

- verify では spotless（129 ファイル clean）、spotbugs（`BugInstance size is 0`）、javadoc、enforcer、surefire が
  実際に走ったことを Maven のログで確認した。checkstyle と pmd は POM に紐づいておらず走らない（レポートの
  ゲート表の「ok」は「失敗しなかった」の意味で、走ったことを示さない）
- コミットメッセージだけを直した `e74b033b` と、検証の途中で使った `128688ee` はツリーが同一。`128688ee` でも
  verify（711 件）と S23（23/23）を確認していた

### 変異で確かめたこと

disabled のリソースが待機中のビルドに渡らないことを確かめるテストが、本当に disabled を見ているかを、
`LockableResourcesManager` を一時的に変えて確かめた。

- 選択時の除外（`areAllAvailable` の `isDisabled()`、あわせて freestyle の選択の `isDisabled()`）を外しても、
  テストは落ちない。取得時の `lock()` → `getCauses`（`getLockCauseDetail` が disabled を含む）が拒むため。
  pipeline の経路では、disabled は選択時と取得時の 2 か所で守られている
- `LockableResource.isDisabled()` を常に false にすると落ちる。テストは disabled を検出している

### upstream との衝突確認（2026-12-03）

`git merge-tree` で、本ブランチと次を合わせた。すべて衝突なし。

| 相手 | 結果 |
|---|---|
| #1136（LockStep のキューを別のストアへ、open） | 衝突なし。#1136 が変えるのは `queuedContexts` の置き場所だけで、本ブランチはキューに触れない。サーバー側の更新が通る `setDisabledCause` / `refreshQueue()` / `save()` / `removeResources` は #1136 で無変更 |
| `upstream/master` `dadd7556`（#1148 リソースの並べ替え） | 衝突なし |
| #1151・#1153（`Messages.properties` / `README.md` が重なる open PR） | 衝突なし |

## 権限の追加（コミット `5359533b`、2026-12-07）

### 経緯

- 2026-12-03、vidhumahajan のレビュー: 「RemoteUse だけで、ロックが保持する資源のラベル・メモ・disabled を変え
  られる。資源のページで disable するには Configure が要る」。Martin が「Remote && configure」を提案
- 2026-12-04、方針を PR にコメント: リモートの要求には、`RemoteUse` に加えて、資源のページで同じ変更をするときの
  権限をオプションごとに求める。disable / enable 用に Disable 権限を新設し、Configure を持てば含まれるようにする
  （設計 §2.1）。vidhumahajan は賛成し、「Disable だけのユーザーには Disable / Enable が見え、Edit / Delete は
  見えない」ことのテストを提案
- 2026-12-05、Martin が #1155 をマージしたあと、本 PR を GitHub の Update branch で rebase し（`0794b028`、
  `git patch-id` は `e74b033b` と一致）、Approve。権限を含めるかへの言葉での返事はなし
- 2026-12-07、権限を `0794b028` の上の 2 つ目のコミットとして追加し、push して再レビューを依頼。CI は全緑。
  vidhumahajan は提案のテストと権限の表に賛成のコメント
- 2026-12-11、Martin が #1150・#1149 をマージするたびに本 PR を rebase（`5858e9f3`・`a54b7b35`。どちらも
  `git patch-id` が rebase 前と一致）。`a54b7b35` でも CI は全緑。mvn verify と E2E を `a54b7b35` で取り直した。
  Martin は同じ日にもう 2 回 rebase し、`fef7b2ed`（#1160 の上、これも `git patch-id` が一致）
- 2026-12-14、#1142（資源の詳細ページ）が先にマージされ、本 PR は衝突した。2026-12-15、Martin から解消の依頼
- 2026-12-16、`upstream/master` `fa1a23e3`（#1183）の上へ rebase して衝突を解消（`b1a7a472`・`5ff44a32`）。
  mvn verify と E2E を `5ff44a32` で取り直した。同日、解消を PR にコメントし、本文の検証結果も差し替えた
- 2026-12-18、Martin が #1186・#1180 をマージするたびに本 PR を rebase（`f1936760`・`235d0e2b`。どちらも
  `git patch-id` が `5ff44a32` と一致）。`235d0e2b` で CI は全緑。mvn verify と E2E を `235d0e2b` で取り直した
- 2026-12-20、#1177（Overview の Queue items にリモートの待ちを数える）がマージされ、本 PR は
  `RemoteApiV1ActionTest` で衝突した（予想していたもの）。`upstream/master` `df4bf07c` の上へ rebase して解消
  （`34a7e31a`・`39db7b27`）。mvn verify・E2E・Windows コンテナの単体テストを `39db7b27` で取り直した

### 差分（`0794b028` → `5359533b`）

| 種類 | ファイル | 行 |
|---|---|---|
| 既存 | `actions/LockableResourcesRootAction.java`（`DISABLE` を新設、`doDisable` / `doEnable` を `DISABLE` で確認） | +14 / -2 |
| 既存 | `actions/RemoteApiV1Action.java`（`doUpdate` で `missingPermissions`、403 `MISSING_PERMISSION`） | +57 / -4 |
| 既存 | `remote/RemoteLockManager.java`（Javadoc の理由づけだけ） | +2 / -2 |
| リソース | `Messages.properties`（Disable の説明）、`table.jelly`（Disable / Enable ボタンの条件を `it.DISABLE` に）、`help-serverId.html`（必要な権限） | +9 / -1 |
| 文書 | `README.md`（権限表に Disable、Reserve に「メモの編集」、RemoteUse から updateLock の節へ、updateLock の節に権限の項目）、`remote-api-curl.md`（必要な権限、エラー表に 403） | +20 / -10 |
| テスト | `RemoteApiV1ActionTest`（+1 本）、`UpdateLockStepRemoteTest`（+1 本）、`LockableResourcesRootActionDisableTest`（+1 本） | +171 |

合計 11 ファイル / +273・-19。追加したテストメソッドは 3 本（PR 全体で 36 本）。

- `RemoteApiV1ActionTest.updateNeedsWhatTheResourcesPageNeedsForTheSameChange`: RemoteUse だけ・＋Disable・
  ＋Configure・＋Reserve の 4 ユーザーで、オプションごとに通る・断られるを確かめる。資源名だけの要求は何も
  要らないこと、未知の lockId にも 403 を返す（ロックを見る前に確かめている）こと、Configure は Disable を
  含むが Reserve は含まないことも
- `UpdateLockStepRemoteTest.theServerChecksThePermissionOfTheClientsUser`: API トークンで認証する実際の往復で、
  Disable が無いとステップが `MISSING_PERMISSION` で失敗して資源は有効のまま、付けると通ること
- `LockableResourcesRootActionDisableTest.theDisablePermissionIsEnoughToDisableAndEnable`: Disable だけの
  ユーザーには Disable / Enable が見えて使え、Edit / Delete は見えず、削除の POST は 403。同じ資源の行で、
  Configure のユーザーには Edit / Delete が見える（vidhumahajan の提案）

### #1142 との衝突の解消（`fef7b2ed` → `5ff44a32`、2026-12-16）

#1142 は、Disable / Enable を含む操作ボタンを `table.jelly` から `_resourceActions.jelly` へ移し、資源の詳細
ページも同じファイルを include するようにした。このコミットの `table.jelly` の 1 行は行き先がなくなったので、
移動先へ付け替えた。1 つ目のコミットは `git patch-id` が変わらない。

| ファイル | 変更 |
|---|---|
| `table.jelly` | upstream のまま（このコミットの変更はなくなった） |
| `_resourceActions.jelly` | Disable / Enable の条件を `it.CONFIGURE` から `it.DISABLE` に（1 行）。詳細ページも `it="${action}"` で同じファイルを include するので、一覧と詳細ページの両方に効く |
| `src/doc/examples/resource-detail-page.md`（#1142 の文書） | 操作の表で、Disable / Enable の権限を Configure から Disable に（1 行） |
| `LockableResourcesRootActionDisableTest` | `theDisablePermissionIsEnoughToDisableAndEnable` に詳細ページの確認を追加（+5 行）。Disable だけのユーザーに Disable が見えて、Edit は見えない |

コミット全体は 12 ファイル / +279・-20（前は 11 ファイル / +273・-19）。テストメソッドの本数は変わらない。#1142 の
`LockableResourceDetailPageTest` は Configure のユーザーで確かめており、Configure は Disable を含むので、変えずに
通る。vidhumahajan が「#1154 の後で詳細ページに Disable のチェックを足す」としていた作業は、同じファイルなので
要らなくなった。

### #1177 との衝突の解消（`235d0e2b` → `39db7b27`、2026-12-20）

#1177 は `RemoteApiV1ActionTest` のヘルパーの前にテストを 1 本足しており、1 つ目のコミットが updateLock のテストを
足した位置と重なった。両方を残し、#1177 のテストの後ろに updateLock の節を置いた。#1177 も `assertNull` の static
import を足していたので、1 つ目のコミットの同じ import は要らなくなった（コミットは 18 ファイル / +1681・-23、
前は +1682・-23）。違いはこの 1 行だけで、2 つ目のコミットは差分の前後の行が変わっただけ（12 ファイル /
+279・-20 のまま）。#1177 が使う `LockableResourcesManager.getCurrentRemoteQueueEntries()` と `RemoteApiClient` は
このブランチで変えていないので、意味の上での衝突もない。

### 検証

#1177 との衝突を解消した `39db7b27`（`upstream/master` `df4bf07c` の上）で取り直した。

| 検証 | 結果 | レポート |
|---|---|---|
| `run-mvn-verify.sh` | **BUILD SUCCESS**。796 件・失敗 0・エラー 0・スキップ 1（既知の `LockStepInversePrecedenceTest`）。796 は `235d0e2b` の 795 に、#1177 の 1 件を足したもの。spotless（143 ファイル clean）、spotbugs（`BugInstance size is 0`）。42 分 | `dev/reports/20261220095240-mvn-verify.md` |
| `run-e2e.sh`（全件） | **33/33 PASS**（function 21 / data 4 / time 6 / scale 2）。S23 は 23 チェックポイントすべて PASS | `dev/reports/20261220103444-e2e-test.md` |
| Windows コンテナでの単体テスト（`run-test.ps1 -Test '*Test'`、条件は `e74b033b` のときと同じ） | **PASS**。796 件・失敗 0・エラー 0・スキップ 1（同じ `LockStepInversePrecedenceTest`）。件数は上の verify と同じ。`UpdateLockStepRemoteTest` は 14 本すべて成功。23 分 | `dev/reports/20261220122156-windows-unittest.md` |

- それより前の `235d0e2b`（`f7d6a18f` の上、verify 795 件）、`5ff44a32`（`fa1a23e3` の上、verify 793 件）、
  `a54b7b35`（`2cbd0df6` の上、verify 734 件）、`5359533b`（`8197ca96` の上、verify 729 件）でも同じ結果だった
  （verify は失敗 0・スキップ 1、E2E は 33/33 PASS）。そのレポート（`20261219083933-mvn-verify.md`・
  `20261219092139-e2e-test.md`、`20261216071544-mvn-verify.md`・`20261216075538-e2e-test.md`、
  `20261211162038-mvn-verify.md`・`20261211165809-e2e-test.md`、`20261207120521-mvn-verify.md`・
  `20261207124141-e2e-test.md`）は git の履歴にある

- E2E 環境のサーバーは「ログインすれば全権限」（`FullControlOnceLoggedInAuthorizationStrategy`）なので、
  クライアントのユーザーは Disable も持つ。権限が足りないときに断る動きは、上の単体テストで確かめている
- load・カバレッジ・UI capture は `e74b033b` のまま（取り直していない）。このコミットが
  変えるのは更新の要求と資源のページの Disable / Enable だけで、load が負荷をかけるロックと解放の経路には
  触れない

### 衝突確認（2026-12-20、`39db7b27` で `git merge-tree`）

- `upstream/master`（`df4bf07c`、#1177 まで）は `39db7b27` の祖先
- 開いている 10 件の PR に、このブランチと衝突するものはない
- #1185・#1178・#1015 は `upstream/master` そのものと衝突しており（#1185 は #1186 と、#1178 は #1177 と）、
  このブランチとは関係しない。#1136・#1151 を含む残りの 7 件とは衝突なし
- それまでの確認では、2026-12-11 まで（`a54b7b35`・`5359533b`）は #1142 と `table.jelly` の 1 行、2026-12-16 と
  2026-12-19（`5ff44a32`・`235d0e2b`）は #1177 と `RemoteApiV1ActionTest` が衝突していた。どちらも上の節で解消した

## コミット

- plugin: `feature/689-remote-update-lock` `e74b033b`「Let updateLock change a resource held on a remote server」。
  origin に push 済み。PR #1154 を draft から外すときに `upstream/master` `dadd7556`（#1148）の上へ rebase し、
  `c1a7ac97` になった。差分は同一（`git patch-id` が一致）なので、上の検証はそのまま当てはまる。2026-12-05 に
  Martin が #1155 の上へ rebase して `0794b028`（これも `git patch-id` が一致）。2026-12-07 に権限の `5359533b`
  「Check the page's permission for each remote updateLock change」を足した。2026-12-11 に Martin が #1150・
  #1149 の上へ 2 回 rebase して `5858e9f3`・`a54b7b35`、同日さらに 2 回 rebase して `e13f2640`・`fef7b2ed`
  （どれも `git patch-id` が一致）。2026-12-16 に #1142 との衝突を解消して `fa1a23e3` の上へ rebase し、
  `b1a7a472`・`5ff44a32`（1 つ目は `git patch-id` が一致、2 つ目は付け替えの分だけ違う）。2026-12-18 に Martin が
  #1186・#1180 の上へ 2 回 rebase し、`1cedb53a`・`235d0e2b`（どちらも `5ff44a32` までと `git patch-id` が一致）。
  2026-12-20 に #1177 との衝突を解消して `df4bf07c` の上へ rebase し、今は `34a7e31a`・`39db7b27`（1 つ目は
  #1177 と重なった import の 1 行だけ違う）
- notes: S23 シナリオ（`73b59d7`）、レポートの入れ替えと README・E2E 仕様のシリーズ表（`2932224`）、
  本サイクルの文書（DESIGN / RESULT の日英、E2E 仕様 S19〜S23、README。`d5eb8e1`）、UI capture への #689 の
  撮影の追加（`1eeecdb`）、load・カバレッジ・UI capture のレポートの入れ替え、Windows コンテナでの単体テストの
  レポートの入れ替え（`c03f518`）。権限の追加では、DESIGN §2.1 の差し替え（`03bfb4b`）、`5359533b` での mvn verify と
  E2E のレポートの入れ替え（`58a6e32`）、この節（`12aa90c`）、`a54b7b35` での取り直し（`180e050`）、#1142 との衝突の解消と `5ff44a32` での取り直し（`a0c2f15`）、`235d0e2b` での取り直し（`6b34fbd`）、#1177 との衝突の解消と `39db7b27` での取り直し（`7db5f9c`）、`39db7b27` での Windows の単体テストの取り直し。あわせて、未コミットの状態のレポートを正式な場所に残さないための
  ガードと pre-commit フック（`c4693eb`・`6f76174`）

## 残課題・次

- **PR**: [#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)（`upstream/master` 向け、
  2026-12-03 に draft で作成し、同日 Ready for review。#689 にも告知のコメント済み）。2026-12-05 に Martin が
  1 つ目のコミットを Approve。2026-12-07 に権限の 2 つ目のコミットを push して再レビューを依頼し、vidhumahajan
  は賛成。2026-12-11 に Martin が rebase（Approve は残っている）。2026-12-14 に #1142 が先にマージされて衝突し、
  2026-12-16 に解消（`5ff44a32`）。2026-12-18 に Martin が #1180 の上へ rebase（`235d0e2b`、CI 全緑、Approve は
  残っている）。2026-12-20 に #1177 がマージされて衝突し、同日解消（`39db7b27`）。Martin の再レビュー待ち
- load・カバレッジ・UI capture は `e74b033b` のまま
- 設計の未決: ロックが保持していないリソースへの更新（設計 §6）
- #1114 の `updateLock` が steal / reserve に広がったら、フィールドを足して同じ endpoint に乗せる
