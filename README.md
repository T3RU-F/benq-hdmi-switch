<p align="center"><img src="assets/icon.png" width="128" alt="BenQ Switch"></p>

# BenQ Switch 5.1

BenQ RL2455 の映像入力を macOS のメニューバーから切り替えます。BenQ 公式製品ではありません。

[DMG をダウンロード](https://github.com/T3RU-F/benq-hdmi-switch/raw/refs/heads/main/downloads/BenQSwitch-5.1.dmg) · [SHA-256](downloads/SHA256SUMS)

Apple Silicon Mac と Linux の2台を使う構成専用です。Linux を HDMI 1、Mac を HDMI 2 に接続します。どちらの接続経路にも DDC/CI が必要です。キーボードとマウスは切り替わりません。

## 導入

1. ディスプレイの DDC/CI をオンにします。
2. Linux には systemd、Python 3、i2c-dev、setfacl、sudo、SSH サーバーが必要です。Mac の SSH 設定に Linux の別名として `display-host` を登録し、接続先のホスト鍵を確認してください。通常ユーザーで `ssh -o BatchMode=yes display-host id` が成功することを確認します。
3. 旧版を終了し、DMG 内の BenQSwitch を Applications へドラッグします。コピーしたアプリを起動します。アプリはローカル署名で、Apple の公証を受けていません。macOS が起動を制限する場合があります。
4. 初回は「設定」から状態を確認します。自動起動と Linux 側の権限設定が必要なら「有効にする」を選びます。Linux の sudo パスワードは SSH 経由で標準入力に渡し、保存しません。設定画面は本体に統合済みです。

## 操作

| 操作 | 初期キー |
|---|---|
| 交互切替・メニューバー左クリック | ⌃⌥0 |
| HDMI 1 に切替 | ⌃⌥1 |
| HDMI 2 に切替 | ⌃⌥2 |

右クリックで切替画面、設定、診断、ログ、キー変更を開けます。Finder で実行中のアプリをもう一度開くと切替画面が表示されます。ウインドウを閉じても常駐します。交互切替は最後に送信した入力から推定します。モニター本体で変更したら、次回は行き先を直接選んでください。

## 画面消灯とログ

HDMI 1 へ移る前に SSH で Linux の画面状態を確認します。GNOME Mutter または X11 の xset で消灯を検出した場合、画面の復帰を試みます。デスクトップ全体の画面が点灯する場合があります。ロック解除やキー入力は行いません。電源状態を判定できない場合は通常の送信を試みます。SSH 接続失敗時は HDMI 1 への送信を保留します。従来どおり Mac 単独で送るには切替画面の復帰チェックを外してください。HDMI 2 に戻る際は Linux から送信するため SSH が必要です。

Linux 本体のサスペンドからの復帰には非対応です。通信失敗時は同じ操作を最大2回再試行します。「送信済み」は実際の表示を保証しません。診断ボタンは画面を起こさず、接続と制御ポートを調べます。

ログは `~/Library/Logs/BenQSwitch/switch.log` に保存します。512 KiB を目安に1世代を退避します。時刻、操作、試行番号、SSH 終了コード、画面状態、送信結果を記録し、SSH の生出力、認証情報、接続先は記録しません。外部への自動送信はありません。

## 設定の範囲

Mac はユーザーの LaunchAgent を使用します。Linux は /etc/benq-input-v4/ と benq-input-v4.service、benq-input-v4.timer を使います。起動15秒後から約40秒間、対象モニターを探し、1台だけ検出できた場合に SSH ユーザーに該当 I²C バスの読み書きを許可します。この権限は同一バスの他の操作にも及びます。「無効にする」は常駐・自動起動・タイマーを停止します。現在の ACL はデバイス再作成まで残ります。

## 開発

macOS と Xcode Command Line Tools、Python 3、Perl を使用します。Mac 側は非公開 IOAVService API に依存します。機種、映像変換アダプター、OS によっては使用できません。

- `python3 tests.py` でオフラインテストを実行します。
- `python3 build.py` で build/BenQSwitch.app を作成します。
- DMG の再作成には Python の ds-store と mac-alias が必要です。downloads フォルダを作成後、packaging で `python3 disk.py` と `python3 verify.py` を実行します。生成後に SHA256SUMS も更新してください。

画面の電源制御は模擬テスト済みです。実際のスリープ復帰、すべての OS とデスクトップ環境での動作は未検証です。
