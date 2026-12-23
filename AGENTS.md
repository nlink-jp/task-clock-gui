# AGENTS.md — task-clock-gui

## Summary

task-clock デーモンの macOS メニューバーフロントエンド (AppKit の
NSStatusItem + リサイズ可能 NSPanel が殻、中身は SwiftUI)。同梱の署名済み task-clock CLI を `--json` で実行して状態を
表示し、trigger / pause / resume / reload を提供する。正常時は無音、超過
とデーモン停止のみメニューバーで発言する。設計の正は
`docs/ja/task-clock-gui-rfp.ja.md`。

- Bundle ID: `jp.nlink.task-clock-gui` / App 名: TaskClock
- Swift SPM (swift-tools 6.0), macOS 14+, darwin/arm64
- 依存: なし（標準フレームワークのみ）。データ経路は同梱 CLI

## Build / test commands

```bash
make build-app   # 署名済み dist/TaskClock.app（../task-clock/dist/task-clock を同梱）
make test        # swift test（Core の純関数テスト 19+件）
make package     # notarize + staple + zip
make run         # デバッグ実行（メニューバーに出る; DEBUG は dev パスの CLI も探す）
```

CLI が無いと build-app は fail-closed（先に `cd ../task-clock && make build`）。

## Structure

```
Sources/TaskClockGUICore/    # 純関数層（テスト対象）
  Models.swift               #   CLI --json の decode（open-set・欠損許容）
  StateMapping.swift         #   表示状態写像・メニューバー集約・時間整形
  BannerState.swift          #   バナーの二系統（poll の問題 / action の返事）
  ClickAway.swift            #   外側クリックと項目自身のクリックの判別
  PopoverLayout.swift        #   ポップオーバー高さ（floor/cap）
  SingleInstance.swift       #   単一インスタンス判定（status-lens から移植）
  BinaryResolution.swift     #   CLI バイナリ解決順（bundled が信頼アンカー）
Sources/task-clock-gui/      # UI 層（薄く保つ）
  Entry.swift                #   @main enum Main: version/help → ガード → App.main()
  App.swift                  #   NSApplicationDelegateAdaptor + placeholder Settings scene
  AppController.swift        #   NSStatusItem + リサイズ可能 NSPanel（起動フック・TCC 要求・ボタン描画）
  AppModel.swift             #   ポーリング（30s/5s）+ App Nap opt-out + アクション + 遷移通知
  CLIRunner.swift            #   CLI 実行 + stderr 分類（daemonDown は独立状態）
  LoginItem.swift            #   SMAppService（曖昧 status は「未登録」に畳む）
  Notifier.swift             #   UNUserNotificationCenter（起動時に許可要求・拒否は stderr）
  PopoverView.swift          #   タスク行 + アクション + デーモン/ログイントグル + エラー表示
  HistoryView.swift          #   run 履歴ビュー（行タップで遷移、戻るで復帰; 表示写像は Core の HistoryRow.swift）
Tests/TaskClockGUICoreTests/ # decode fixture / 状態写像 / レイアウト / ガード / 解決順
```

## Gotchas

- **The release build pins the linked SDK.** macOS decides which generation of
  window chrome to draw from `LC_BUILD_VERSION`'s sdk field, and the Xcode 27 /
  Swift 6.4 `swift build` stamps it with the deployment target, not the SDK it
  compiled against — an app shipped that way draws with the previous design
  (square window corners). `make build` passes `-platform_version macos
  $(MACOS_MIN) $(MACOS_SDK)` (the minimum read from Package.swift, so it is
  stated once), and `make verify-release` fails if the built bundle's sdk is not
  the current one. Signing, notarization and every test pass either way, so the
  gate is the only thing that can catch it.
- **通知許可プロンプト未回答のまま kill 厳禁**（永久 denied 化 — 復旧は
  System Settings › Notifications のみ）。.app スモークテストで kill する前に
  プロンプトの有無を必ず確認。TCC 要求は AppStart.once（起動時）にある。
- daemonInstalled（plist 存在）と daemonUp（API 応答）は別状態。plist パスは
  Core の `daemonPlistPath`（CLI の label `jp.nlink.task-clock` が契約）。
- **パネル内コントロールにキーボードフォーカスを与えない** — 全 Button/Toggle
  に `.focusable(false)`（実地事故: 電源スイッチにフォーカスが乗り、Space
  誤打でデーモン停止 → タスク道連れ）。コントロール追加時も必ず付けること。
- **殻は AppKit**（AppController: NSStatusItem + NSPanel）— MenuBarExtra は
  ユーザーリサイズ不可のため移行済み（グリップ方式は違和感で廃案）。NSPanel の
  鉄則: styleMask に `.nonactivatingPanel` 必須（無いと起動直後~30s 開かない）、
  `hidesOnDeactivate` 禁止（isVisible が腐りトグルが空振り）、click-away は
  applicationDidResignActive で明示 orderOut + 表示直後 0.5s の grace、
  setFrameAutosaveName + 表示時に visibleFrame へクランプ。移植元は
  instant-translate の AppController。
- **パネルを開いている間、メニューバー項目は押された見た目にならない（既知の制限・
  サイズ変更と引き換えに受け入れた）。** macOS 27.0 で実測（2026-09-21、項目の矩形を
  60 fps で撮影）: 押している間だけ点き、離した瞬間に消えて、開いている間ずっと消えたまま
  （5/5）。表示中のハイライトは、NSPopover と MenuBarExtra の内部が AppKit の**非公開**の
  仕組みで点けている。`button.highlight(true)` / `isHighlighted` は画面に出ない（呼ぶ
  時機を 5 通り変えてすべて消灯）。非公開の呼び出しはパネルからでも効くが使わない
  （動作保証を失う・利用者方針）。公開 API で点けるには MenuBarExtra か popover に
  載せるしかなく、どちらもユーザーリサイズができない — 利用者判断でサイズ変更を残した。
  詳細は knowledge の macos-gui「メニューバー項目の『開いている間のハイライト』は器が決める」。
- **クローズ経路は hidePanel() 一本**: click-away・トグル・resign・Esc
  (StatusPanel.onCancel→cancelOperation) すべて経由。新しい閉じ方を足すときも
  必ずここを通す — 素通りするとモニタ解除と popoverClosed が飛ぶ (検証指摘 A2)。
- **パネル内容は開いた時だけ生成** (showPanel で NSHostingView 構築、hidePanel で
  破棄) — 非表示中に SwiftUI ツリーを描画させない。pre-warm を復活させない。
- **SF Symbol は Core の Symbols インベントリ経由のみ** — view に文字列直書き
  禁止。実在テスト (SymbolResolutionTests) が全名を NSImage 解決する。
- willPresent は [.banner, .list, .sound] — .list が無いと前面時の通知が
  通知センターに残らない。
- **click-away は didResignActive だけでは不完全** — .nonactivatingPanel は
  アプリが一度も active にならない経路があり resign が来ない。表示中のみ
  global+local マウスモニタで自前クローズ（status-lens 移植; local は
  status button の window を除外しないと close→再 open で閉じられなくなる。
  NSEvent は非 Sendable — window を先に取り出してから assumeIsolated）。
- **外側クリックで閉じる処理は必ず `closeByClick()`（Core の `ClickAway`）を通す** —
  macOS は項目自身のクリックを、項目の action より先に「ほかのアプリでの
  クリック」（global モニタ）や resign として知らせることがある。位置を見ずに
  閉じると、続く togglePanel が「閉じている」と見て開き直す（実機で確認
  2026-12-23）。local モニタの window 比較では防げない。ポインタが項目の枠内なら
  閉じずに action に任せ、枠の分からない別ディスプレイの項目は、閉じた直後
  0.4 秒の action を同じクリックとみなして開かない。項目の action は左クリックで
  しか走らないので、右クリックは項目の上でも閉じる（任せると誰も閉じない）。合成クリックでは再現
  しないので、ここを触ったら実機で「もう一度押すと閉じたまま」を確かめる。
- タスク行の HStack: テキスト側は `frame(maxWidth:.infinity)` + truncate、
  コントロール側は `fixedSize()+layoutPriority(1)` — 長い状態文でボタンが
  押し出される回帰を防ぐ組。片方だけでは効かない。
- 即時実行ボタンは 2 クリックインターロック（TaskRow の runArmed、3s で
  自動解除）— 単発クリックでタスクを起動させない（ユーザー要件）。
- **電源スイッチ = 動作意図**（`task-clock start`/`stop` 経由）。未インス
  トール機での最初の ON だけは install（登録+起動）を兼ねる — Install
  ボタンは置かない（ユーザー指摘）。OFF は常に stop のみで uninstall には
  しない（「止めるためにアンインストール」の再演禁止 — 実地事故起点）。
  uninstall はフッター上段・Reload の右隣の icon+label ボタン（2 クリック
  インターロック; 武装は**色のみ橙**でラベルは「Uninstall」のまま —
  文言変更は視覚ノイズというユーザー指摘。未インストール時は同じ位置が
  Install）。
  install/start の分岐は enqueueLifecycle の body 内で plist 実在を読んで
  決める（UI 状態のキャプチャは連鎖中に古びる）。
- **見た目の統一ルール**（ユーザー指摘「がちゃがちゃ」起点）: 状態表示は
  ランプ色文法のドット 1 種（per-state シンボル禁止・理由は caption が
  語る）。文字 3 段（headline/body/caption 灰）。スイッチは右端 1 列。
  ヘッダー構成は全状態で不変（要素の出没でレイアウトを動かさない —
  Restart は stalled 本文側・鮮度は ランプ tooltip・cron は履歴ヘッダー）。
  フッターは 2 段: 上段 = borderless icon+label の Reload と
  Install/Uninstall、下段（最下段）= ログイン時起動 checkbox（左）と
  バージョン + 電源アイコン Quit（右; 確認なし — アプリ終了はデーモンに
  触れない）。ヘッダーの右端はスイッチのみ。
- 状態は三層: installed（plist 有無）× enabled（launchd の disable 記録 =
  永続的な意図; `launchctl print-disabled` を DaemonControl が読み、解析は
  Core の `daemonEnabledInDump` — 旧形式 `=> true` も disabled）× up（API
  応答）。ランプ: 緑=up / 橙=installed+enabled+!up（異常・Restart 付き）/
  灰=stopped（意図的）または notInstalled。判読不能 dump は enabled 扱い
  （勝手に「意図的停止」を発明すると down 通知が黙る）。
- **daemon-down 通知は「動くはずなのに落ちた」ときだけ**（KeepAlive 失敗 =
  異常）。意図的停止（stop の disable / uninstall の登録抹消）は通知しない —
  意図は intent フラグでなく観測可能な状態（installed && enabled）から
  導く。transitionEvents のテストがこの規則を固定。
- **失敗バナーの条件は「同 id の open→failed 遷移」も含む** — lastRun には
  実行中の open 行が入るため、新 id 判定だけだと 1 ポーリング間隔より長い
  run の失敗が全部沈黙する（検証パスの指摘）。exit code なしの終了
  （adopted run の finalize = 不明）は失敗ではない — バナー禁止。
- **ライフサイクル操作は enqueueLifecycle で直列化**（Task chain、detached —
  CLI はブロッキングなので main actor で走らせない）。並行 launchctl の
  interleave はスイッチと実状態の乖離を生む。
- adopted run は `running (unmanaged)` 表示（releasedUnmanaged を decode）。

- CLI の stderr 文言（"daemon is not running" 等）に `CLIRunner.classify` が
  依存。CLI 側の文言変更時はここも追随（テストが fixture で守る）。
- `history` の CLI フラグは位置引数の**前**（stdlib flag: `history -limit 5 <task>`）。
- デーモン停止 (`CLIError.daemonDown`) はエラーバナーにしない — 独立した
  表示状態（menu bar `clock.badge.questionmark` + ポップオーバー案内文）。
- **バナーは二系統（Core の `BannerState`）— poll がアクションの返事を消して
  はならない**。アクションは完了直後に自分で再ポーリングするので、単一
  フィールドだと成功ポーリングが約 100ms でメッセージを消し、拒否された
  trigger（already_running 等）が完全に沈黙する（実地事故 2026-09-13）。
  poll は `pollFinished` で自分の系統だけ、アクションは `actionFinished` で
  自分の系統だけを書く。表示は action 優先、action 側は次のアクションか
  パネルクローズまで残す。アクションの結果表示を増やすときも必ずこの型経由。
- 詳細な罠一覧は CLAUDE.md の invariants を参照。
