# CLAUDE.md — 静止画スクリーンセーバー（macOS App Extension 方式）

このリポジトリは、指定した画像を表示するだけの macOS スクリーンセーバーを作るためのもの。作者本人だけが自分の Mac で使う。配布はしない。

## 0. 作業ルール

- 返答とドキュメントは日本語。結論を先に書き、理由は必要な分だけ書く。
- 事実を前提にするときは一次情報で確認し、出典を示す。一次情報とは Apple の公式ドキュメント、SDK ヘッダ、システムバンドルの Info.plist、実機での計測値。確認できていないことは「未確認」「推測」と明記し、事実と分けて書く。
- 決めかねることは推測で進めず、作者に質問する。特に、仕様の変更や、取り消しにくい操作（システム設定の変更、`pluginkit -r`、ファイルの削除など）の前には必ず確認する。
- 実機でなければ確認できない操作（システム設定での選択、スクリーンセーバーの起動と解除、パスワード入力）は作者に頼む。そのときは手順と、観察してほしい点を具体的に伝える。
- 「性能が最優先」。表示中も、解除して通常使用に戻ったあとも、メモリと CPU の負荷を最小にする。推測で終わらせず、計測で示す。
- コミットは作業単位で細かく分ける。仕様と違う実装にした場合は、このファイルの「決定ログ」に理由を追記する。

## 1. 背景と目的

- 作者はこれまで ArtSaver（.saver 形式）を使ってきた。しかし解除して作業に戻ったあとも `legacyScreenSaver` が約 1GB のメモリを持ったまま残る。これを解消したいのが今回の動機。
- 原因は legacy 方式の不具合。Sonoma 以降、ScreenSaverView が破棄されずに溜まっていき、解除後も legacyScreenSaver（Wallpaper）が MB から GB 単位のメモリを使い続ける。
  - 出典: https://lists.apple.com/archives/cocoa-dev/2024/Sep/msg00001.html
  - 出典: https://developer.apple.com/forums/thread/787444 （FB19204084 ほか）
- このため、.saver（legacy 方式）は使わず、**スクリーンセーバー用の App Extension（.appex）方式**で作る。
  - これは Apple 自身のスクリーンセーバーが使っている仕組みで、Aerial 4 も移行済み。
  - ただし**プライベート API**（Apple が公式に文書化していない拡張ポイント）を使う。OS のアップデートで壊れる可能性がある。自分専用なので、そのリスクは受け入れる。
  - 出典: https://github.com/AerialScreensaver/Aerial （README）
  - 出典: https://github.com/AerialScreensaver/AppexSaverMinimal （README / BACKGROUND.md）
  - 出典: https://aerialscreensaver.github.io/developers/appex-lifecycle/

### 不採用にした案とその理由

- **A: legacy 方式で終了時に `exit(0)` する** → 不採用。Tahoe では「macOS がサードパーティ製セーバーを起動しなくなり、黒画面が続いて再起動するまで直らない」という報告がある（Aerial 開発者、上記 787444 スレッド）。終了と再起動の競合で黒画面になるという指摘もある（https://wadetregaskis.com/how-to-make-a-macos-screen-saver/）。
- **B: legacy 方式で古いインスタンスを停止して放置する** → C（App Extension 方式）が動かなかった場合の予備案。
- **自前アプリで全画面表示する** → 不採用。通常のウィンドウはロック画面の上に出せないため、OS の画面ロックと連携できない。さらにアイドル検知のため常駐が必要になり、性能面の利点もない。

## 2. 対象環境

- 2019 年 16 インチ MacBook Pro（Intel i9-9980HK、32GB、Radeon Pro 5600M）、macOS 26.7.3（Tahoe）。この 1 台で動けばよい。
- 画面は 3 枚（2026-12-04、拡張のログに出した `NSScreen` の値）。
  - 内蔵: 2048×1280 pt @2x（4096×2560 px）。ネイティブ 3072×1920 より大きいスケーリング表示。
  - 外部: 1920×1080 pt @1x が 2 枚。
- Xcode 26.6（17F113）。

## 3. 要件（確定）

| 項目 | 内容 |
|---|---|
| 表示 | 指定画像を、アスペクト比を保ったまま**画面を埋めるように拡大し、中央を基準に切り抜く**（aspect fill）。黒帯は出さない |
| 演出 | 一切なし。拡大アニメーション、トランジション、時計などの重ね表示も付けない。表示するだけ |
| 画面ロック | macOS 標準のスクリーンセーバーとして動かし、OS の「スクリーンセーバ開始後にパスワードを要求」がそのまま機能すること |
| 選択方法 | システム設定（壁紙 → スクリーンセーバ）から選べること |
| マルチディスプレイ | 全画面に同じ画像を表示する（ディスプレイごとに別画像にするのは将来の拡張） |
| 画像ソース | 固定のフォルダ 1 つ。1 枚だけ置いてもよいし、複数枚置いてもよい。隠しファイルと画像以外のファイルは無視する |
| 対応形式 | ImageIO が読める一般的な画像形式（JPEG / PNG / HEIC など） |
| 設定 | 同じフォルダに置いた `config.json` で行う。設定 UI（オプションパネル）は作らない |
| `config.json` がない場合 | `{"mode":"random","interval":0}` として扱う |
| `random` | 起動のたびにランダムに 1 枚選ぶ。`interval > 0` なら、その秒数ごとにランダムに切り替える。直前と同じ画像は避ける |
| `sequential` | 毎回 1 枚目から始め、Finder と同じ自然順（`localizedStandardCompare`）に `interval` 秒ごとに切り替える。前回の表示位置は保存しない |
| フォルダの再読み込み | 起動時だけ |
| 読み込みに失敗したとき | 黒画面を表示する |

## 4. 設計

### 4.1 構成

- ホストアプリ（登録用の最小限のもの）と、それに埋め込んだ `.appex` の 2 ターゲット。
- 土台は AppexSaverMinimal（MIT ライセンス）。参照用には `~/ghq` の外などリポジトリ外に clone して使い、取り込んだコードにはライセンス表記を残す。
- Xcode プロジェクトは AppexSaverMinimal を複製して改名する。PaperSaver、設定画面、虹色のアニメーションは削る。

### 4.2 Info.plist（拡張側）

AppexSaverMinimal の BACKGROUND.md の記載に基づく。

- `CFBundlePackageType = XPC!`
- `NSExtension` 辞書の中:
  - `NSExtensionPointIdentifier = com.apple.screensaver`
  - `NSExtensionPointVersion = 1.0`
  - `NSExtensionPrincipalClass = $(PRODUCT_MODULE_NAME).<Extension クラス名>`
- ルート直下:
  - `NSExtensionContextClass = ScreenSaverExtensionContext`（ないと macOS 14/15 で落ちたという報告あり）
  - `ScreenSaverViewControllerClass = $(PRODUCT_MODULE_NAME).<ViewController クラス名>`
  - `SSENeedsAnimationTimer = false`（`animateOneFrame` を毎フレーム呼ばせない）
  - `SSEHasConfigureSheet = false`

### 4.3 ライフサイクル（AppexSaverMinimal の計測結果に基づく。macOS 27.2 は同プロジェクトの計測、macOS 26.7.3 はフェーズ 1 の計測。データは `docs/phase1/`）

- `isPreview` はビューの初期化には渡されない。ビューは `frame: .zero, isPreview: false` で作り、autoresizing でサイズに追従させる。
- **開始**: `viewDidMoveToWindow()` でウィンドウが付き、かつ bounds が 0 でなくなった時点で読み込みと表示を始める。サイズの確定は `setFrameSize` や `layout` で拾う。`startAnimation()` も開始のきっかけとして扱い、何度呼ばれても問題ない（冪等な）作りにする。26 でも `startAnimation()` は 1 回の表示で複数回呼ばれた。
- **終了**: `stopAnimation()` は、解放されるビューには呼ばれない。ウィンドウが nil になる `viewDidMoveToWindow()` と `stopAnimation()` の**どちらが来ても**、タイマー、オブザーバ、画像参照をすべて解放する。26 ではどちらも来ないまま、プロセスごと終了した。
- **0×0 のインスタンス**: システム設定の画面が持つインスタンスは、最後までサイズ 0 のまま。何もしない（デコードしない）。26 ではシステム設定を開くと拡張のプロセスが 2 つ起動し、閉じると終了した。
- **プロセス**: macOS 26 では、表示のたびに新しいプロセスが起動し、解除後はたいてい数秒で終了する。27.2 では WallpaperAgent がプロセスを残して再利用するという報告があるため、OS の更新に備えて解放処理は残す。**全ビューが解放された時点で共有キャッシュも空にする**（参照カウントで管理）。
  - フェーズ 4 で、解除後にプロセスが残る回があった（自動テストで 10 回中 3 回）。そのとき、ビューにはウィンドウが外れる通知も `stopAnimation()` も来ず、次の起動まで（3 分以上）画像を持ったまま残った。対策として `didstop` で全ビューを外す（下記）。
  - ディスプレイの抜き差しのたびに、ホストはプロセスごと作り直して表示し直す。
  - 26 でも、残ったプロセスが次の起動で再利用されることがある（2026-12-04 に 1 回確認）。`didstop` でビューの状態を戻しているので、再利用されても正しく始め直せた。
- **プロセスの土台のメモリ**: 画像なしで約 12 MB。うち約 6.4 MB は AppKit / CoreUI のキャッシュが持つ ColorSync の色変換テーブル（352 KB × 18、ディスプレイ 3 枚分）で、画像や色指定とは関係なく、ウィンドウを出すだけで作られる。こちらのコードからは消せない。CoreGraphics の画像キャッシュにもデコード済みの画素が残るが、purgeable（volatile）で物理メモリは使わない。
- **インスタンスの区別**: 拡張のプロセスの PPID はすべて 1（launchd）で、親プロセスでは区別できない。生きている期間（システム設定を開いている間か、ScreenSaverEngine が動いている間か）、`isPreview`、ビューのサイズで区別する。
- `exit(0)` は使わない。
- 分散通知 `com.apple.screensaver.didstop` を受けたら、全ビューから画像を外してセッションを終える（ビューの状態も戻すので、再利用されても通常の開始処理で始め直せる）。26 では、残ったプロセスにもこの通知は届き、外したあとの footprint は 18 MB → 12 MB になった。

### 4.4 描画

- view は `wantsLayer = true` にする。ただし backing layer の `contents` は直接書き換えず、**専用のサブレイヤー**に画像を載せる。
  - `contentsGravity = .resizeAspectFill`
  - `masksToBounds = true`
  - `contentsScale = window.backingScaleFactor`
- `contents` には CGImage ではなく **IOSurface**（BGRA、元画像の色空間を `kIOSurfaceColorSpace` で付ける）を渡す。CGImage だと Core Animation が自前のコピーを持ち、画像 1 枚分のメモリが余計にかかる（フェーズ 4 で計測。1536×1024 で 24 MB → 18 MB）。
- 画像を差し替えるときは `CATransaction.setDisableActions(true)` で暗黙アニメーションを止める。
- `animateOneFrame` での描画はしない。

### 4.5 デコード

- ImageIO の `CGImageSourceCreateThumbnailAtIndex` を使う。オプションは次のとおり。
  - `kCGImageSourceCreateThumbnailFromImageAlways`
  - `kCGImageSourceCreateThumbnailWithTransform`（EXIF の向きを反映）
  - `kCGImageSourceShouldCacheImmediately`
  - `kCGImageSourceThumbnailMaxPixelSize`
- `MaxPixelSize` は「画面を覆うのに必要な最小の長辺」とする。
  - 画像の寸法は **EXIF の向きを反映した後**の幅・高さを使う（Orientation 5〜8 のときは幅と高さを入れ替える）。
  - `scale = max(画面幅px / 画像幅, 画面高px / 画像高)`、`maxPixel = ceil(画像の長辺 × scale)`。画面サイズ（px）は point サイズ × backingScaleFactor。
  - デコードは、全画面のうち最大の必要サイズ（現状は内蔵の 4096×2560 px）で 1 回だけ行い、全ビューで共有する。キャッシュのキーには「パス + 目標サイズ」を使う。
- 画面の比率に合わせて切り抜いてから保持する最適化はしない。比率の異なる画面（16:10 と 16:9）が混在し、1 枚を共有できなくなるため。
- デコードはメインスレッド以外で行い、レイヤーへの反映はメインスレッドで行う。
- メモリの目安: 4096×2560 の RGBA で約 40MB（計算値）。画像の比率が画面と違う場合は、その分大きくなる。

### 4.6 タイマー

- `DispatchSourceTimer` を使い、leeway を大きめに取る。`interval == 0` ならタイマーを作らない。

### 4.7 画像フォルダとサンドボックス

- 拡張はサンドボックス内で動く。`NSHomeDirectory()` は拡張のコンテナを指す。
- 第 1 案: 拡張に `com.apple.security.assets.pictures.read-only` を付け、`~/Pictures/<フォルダ名>` を読む。ピクチャフォルダへの読み取り専用アクセスを許可する公式の entitlement（https://developer.apple.com/documentation/bundleresources/security-entitlements ）。実際のパスは `getpwuid(getuid())` で得たホームから組み立てる。
  - フェーズ 2（2026-12-04、macOS 26.7.3）で、この方式で一覧と画像の読み込みができた（11 件を一覧し、1 枚のサイズを ImageIO で読めた。サンドボックスの拒否ログはなし）。
  - `FileManager.default.urls(for: .picturesDirectory, ...)` は拡張のコンテナ内のパス（`~/Library/Containers/<bundle id>/Data/Pictures`）を返すため使わない。
- 第 2 案（第 1 案で読めない場合の予備）: 拡張コンテナ内（`NSHomeDirectory()` 配下）のフォルダを使う。コンテナ名を決め打ちしない。
- フォルダは `~/Pictures/PlainSaver`。

### 4.8 登録・署名

- 登録するのは `~/Applications/` に置いた Release ビルドだけにする。手順は `scripts/install.sh`（`xcodebuild install` で `~/Applications` に直接ビルドし、`pluginkit -a` する）。
  - Xcode は macOS のアプリをビルドすると必ず LaunchServices に登録し（`lsregister -f -R -trusted`）、それで中の拡張も登録される。止めるビルド設定はない（swift-build の `ProductPostprocessingTaskProducer.swift`、`addAppProductRegistrationTasks`。2026-12-04 に実機でも確認）。
  - そのため、確認用の Debug ビルドは拡張のスキーム（`PlainSaverExtension`）だけをビルドする。拡張だけなら登録されない。ホストアプリを Debug でビルドすると、その場所も登録されてしまう。
  - 理由 1: 同じ拡張が複数の場所に登録されていると、意図しないコピーが読み込まれて黒画面になることがある（AppexSaverMinimal の README）。
  - 理由 2: 選ばれているコピーの登録が外れ、同じ bundle ID の別のコピーが登録されている状態で WallpaperAgent が起動し直すと、スクリーンセーバーの選択が既定に戻る（2026-12-04 に再現。別のコピーがなければ保たれる）。`install.sh` は、`~/Applications` 以外のコピーが登録されていると、入れ直しの前後で止まる。
- 登録は `pluginkit -a <appex>`、確認は `pluginkit -m -v -D -A -i <bundle id>`。読み込まれたバンドルのパスをログに出す。
- リビルド後は `killall WallpaperAgent` を実行し、システム設定を開き直す（AppexSaverMinimal の README / BACKGROUND.md より）。選択が外れていないかも確認する。
- 署名は作者の Apple ID（Personal Team、Team ID `5K5A73CX6M`）による自動署名。これで登録と読み込みができることを確認した（フェーズ 1）。

## 5. 進め方（フェーズごとに、終わったら作者に報告して判断を仰ぐ）

### フェーズ 1: C（App Extension 方式）が手元で成立するかの検証【ここで続行するか判断する】

1. 作業前に環境を確認する: `sw_vers`、`xcodebuild -version`、`uname -m`。
2. AppexSaverMinimal をリポジトリ外に clone し、**ほぼそのまま**ビルド、署名、登録する。
3. 作者に依頼: システム設定で選べるか、スクリーンセーバーとして表示されるか、ロックとパスワード要求が機能するか。
4. 計測: 起動と解除を 10 回繰り返し、拡張プロセスのメモリ（`footprint <pid>` や `vmmap --summary`、アクティビティモニタの「メモリ」列）を、表示中と解除直後、解除して 1 分後に記録する。増え続けないか、解除後に何 MB 残るかを見る。
5. `log stream --predicate 'subsystem == "<bundle id>"'` などでライフサイクルを記録し、§4.3 の内容が macOS 26 でも成り立つか確認する。
6. 結果を表にまとめて報告する。成立しない場合は B（legacy 方式 + 古いインスタンスの停止）に切り替えるかを作者と相談する。

### フェーズ 2: 画像フォルダの読み込み可否

- §4.7 の第 1 案（entitlement + `~/Pictures`）が実際に読めるか、最小のコードで確認する。だめなら第 2 案に切り替える。

### フェーズ 3: 実装

- 画像の読み込み部分: フォルダの走査、自然順の並び替え、`config.json`、ImageIO での縮小デコード、参照カウント付きのキャッシュ。
- 表示部分: 専用サブレイヤー、ライフサイクル（§4.3）、切り替えタイマー。
- 純粋なロジック（ファイルの絞り込み、並び替え、乱数選択の重複回避、サイズ計算、config の解析）は拡張から切り離し、ユニットテストを書く。

### フェーズ 4: 実機テスト

- ロックとパスワード要求、スリープからの復帰、外部ディスプレイの抜き差し、10 回連続での起動と解除、表示中と解除後のメモリと CPU。
- スクリーンセーバーの選択が、再起動・スリープ復帰・WallpaperAgent の再起動のあとも保たれるか。既定に戻る原因（`pluginkit -r` なのか、WallpaperAgent の再起動なのか）の切り分け。
- 縦長、横長、EXIF 回転あり、巨大な画像、壊れたファイル、空のフォルダ、`config.json` が不正、の各ケース。

## 6. 未確認事項

フェーズ 1 で解消したもの（2026-12-04、データは `docs/phase1/`）:

- macOS 26.7.3 で App Extension 方式が動くか → 動いた。システム設定で選べ、3 台すべてに表示され、13 回とも解除時に認証を求められた（Touch ID で解除）。拡張が選ばれていた 9 回はすべて表示され、黒画面はなかった（作者の目視）。
- Personal Team 署名で登録と読み込みができるか → できた。
- 解除後に残る拡張プロセスのメモリ量 → 0 MB（プロセスが終了する）。表示中は 15 MB（テンプレートのまま）。比較用の ArtSaver は解除後も残り、1 回あたり約 240 MB 増えた。
- §4.3 の挙動が macOS 26 でも同じか → プロセスの再利用以外は同じ。違いは §4.3 に記載した。

フェーズ 2 で解消したもの（2026-12-04）:

- 拡張から `~/Pictures` を読めるか → 読めた（§4.7）。

フェーズ 4 で解消したもの（2026-12-04、データは `docs/phase4/`）:

- 画像のケース（EXIF 回転、縦長、横長、巨大、壊れたファイル、空のフォルダ、不正な config.json、隠しファイル、画像以外）→ すべて期待どおり。
- 10 回連続の起動と解除、パスワード入力での解除、スリープからの復帰、外部ディスプレイの抜き差し → 問題なし。
- 選択は、同じパスへの入れ直し、WallpaperAgent の再起動、スリープ、登録を外す（+ WallpaperAgent の再起動）のどれでも保たれた。
- 選択は `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` に、拡張の**ファイルパス**（`module.relative`）で保存される。既定に戻る条件は §4.8 の理由 2（再現済み）。
- 表示中の MALLOC_MEDIUM 約 6.4 MB の正体は、AppKit / CoreUI の色変換テーブル（§4.3）。
- 起動と解除は、画面ロックを一時的に切れば `open -a ScreenSaverEngine` と `osascript -e 'tell application "System Events" to stop current screen saver'` で自動化できる。`killall ScreenSaverEngine` は loginwindow が「動作中」のまま残って次の起動を拒むので使わない。

残っているもの:

- 再起動のあとも選択が保たれるか（作者の都合のよいときに確認する）。

## 7. 決定ログ

- 2026-12-03: legacy の .saver 方式（A: exit(0) / B: 停止して放置）ではなく、App Extension 方式（C）を採用。理由は §1。
- 2026-12-03: 設定 UI は作らず、`config.json` で設定する。`sequential` は前回位置を保存しない。読み込み失敗時は黒画面。
- 2026-12-04: フェーズ 1 で App Extension 方式が成立したため、この方式で続行する。解除後に拡張のメモリが残らないことを計測で確認した（§6）。
- 2026-12-04: デコードは全画面で必要な最大サイズで 1 回だけ行って共有し、画面の比率での切り抜きはしない。比率の異なる画面が混在するため（§4.5）。
- 2026-12-04: 登録は `~/Applications/` の Release ビルドだけにし、Debug ビルドでは自動登録しない。二重登録と、選択が既定に戻る問題への対策（§4.8）。
- 2026-12-04: Xcode プロジェクトは AppexSaverMinimal を複製して改名する。ライセンス表記は残し、PaperSaver、設定画面、虹色のアニメーションを削る。署名、登録用のビルドフェーズ、Info.plist がフェーズ 1 で動作を確認済みのため（§4.1）。
- 2026-12-04: プロダクト名は PlainSaver（bundle ID `com.shuheykoyama.PlainSaver`）、画像フォルダは `~/Pictures/PlainSaver`。
- 2026-12-04: テンプレートの登録用ビルドフェーズは削除し、`scripts/install.sh` で登録する。Xcode がビルドしたアプリを必ず LaunchServices に登録するため、ビルドフェーズを Release に限っても、ビルドした場所が登録されてしまう（§4.8）。
- 2026-12-04: フェーズ 2 で第 1 案（entitlement + `~/Pictures/PlainSaver`）が読めたため、これを採用する。パスは `getpwuid` のホームから組み立てる（§4.7）。
- 2026-12-04: `config.json` が不正なとき（JSON でない、未知の mode、負や文字列の interval）は既定値（random / 0）を使いエラーをログに出す。キーが欠けているだけなら、その項目だけ既定値。画像が 1 枚ならタイマーを作らない（仕様に定めがなかったため、作者に報告のうえこの扱いにした）。
- 2026-12-04: レイヤーには CGImage ではなく IOSurface を渡す。Core Animation のコピーがなくなり、表示中のメモリが画像 1 枚分減るため（§4.4）。
- 2026-12-04: `com.apple.screensaver.didstop` を解放の予備ではなく正式なきっかけとして扱う。macOS 26 で、解除後に何の通知もなく残るプロセスが画像を持ち続けたため（§4.3）。
- 2026-12-04: `install.sh` は、同じ bundle ID のコピーが `~/Applications` 以外にも登録されていたら止まる。選択が既定に戻る条件を再現で特定したため（§4.8）。
- 2026-12-04: 表示中の MALLOC_MEDIUM 約 6.4 MB（AppKit / CoreUI の色変換テーブル）は対処しない。画像と無関係にウィンドウを出すだけで作られ、こちらのコードから消す手段がないため（§4.3）。
