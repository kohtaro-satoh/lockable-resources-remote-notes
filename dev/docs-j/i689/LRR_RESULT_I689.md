# #689 結果（remote の updateLock：`POST /lease/{lockId}/update`）

> 設計: [LRR_DESIGN_I689.md](LRR_DESIGN_I689.md)
> ブランチ: `feature/689-remote-update-lock`（コミット `e74b033b`、`upstream/master` `f79dbf95` の上の 1 コミット、
> origin に push 済み）
> PR: [jenkinsci/lockable-resources-plugin#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)

## 概要

`lock(serverId:)` で保持しているリソースを、同じ `serverId` を付けた `updateLock` でサーバー上で変えられるように
した。典型は、`lock()` の closure の中で例外を捕まえて、壊れたかもしれないリソースを disable してから解放する
使い方。リソースは解放後も disabled のままで、メンテナが enable するまでどのビルドにも渡らない。

サーバーは `POST /lease/{lockId}/update` で `updateLock` のオプションをそのまま受け、ローカルのステップと同じ
コード（`UpdateLockStepExecution.apply()`）で実行する（等価透過）。更新できるのはそのロックが保持している
リソースだけなので、remote の要求がサーバーにリソースを作ることはない。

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

すべて `--debug` なし（plugin・notes ともコミット済みの状態から再現できるレポート）。load とカバレッジは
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

## コミット

- plugin: `feature/689-remote-update-lock` `e74b033b`「Let updateLock change a resource held on a remote server」。
  origin に push 済み。PR #1154 を draft から外すときに `upstream/master` `dadd7556`（#1148）の上へ rebase し、
  `c1a7ac97` になった。差分は同一（`git patch-id` が一致）なので、上の検証はそのまま当てはまる
- notes: S23 シナリオ（`73b59d7`）、レポートの入れ替えと README・E2E 仕様のシリーズ表（`2932224`）、
  本サイクルの文書（DESIGN / RESULT の日英、E2E 仕様 S19〜S23、README。`d5eb8e1`）、UI capture への #689 の
  撮影の追加（`1eeecdb`）、load・カバレッジ・UI capture のレポートの入れ替え、Windows コンテナでの単体テストの
  レポートの入れ替え（`c03f518`）

## 残課題・次

- **PR**: [#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)（`upstream/master` 向け、
  2026-12-03 に draft で作成し、同日 Ready for review。#689 にも告知のコメント済み）
- 設計の未決: ロックが保持していないリソースへの更新（設計 §6）
- #1114 の `updateLock` が steal / reserve に広がったら、フィールドを足して同じ endpoint に乗せる
