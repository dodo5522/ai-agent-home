# Herdr 環境の撤去

Rex への移行後、通常の SSH シェルから実行してください。Herdr の Pane 内では
Herdr を停止すると接続が終了します。まず内容を確認します。

```bash
bin/herdr-uninstall
```

出力されたファイル、mise の Herdr バージョン、systemd 操作を確認した後に実行します。

```bash
bin/herdr-uninstall --execute
```

指定された Herdr 専用の実行入口、unit、Skill、設定ファイルを削除し、mise 管理の
Herdr をアンインストールします。対象のシンボリックリンクは拒否します。user systemd
に接続できない場合はエラーで停止します。unit がすでに存在しない場合は再実行できます。
`--skip-systemd` は利用者が別途 unit の停止を完了した場合に限り使ってください。
途中でエラーが発生した場合は、表示された処理結果を確認してから再実行してください。

Codex セッション、Herdr の session データ、タスク状態、worktree、リポジトリの
`tools/herdr_*` ソースは削除しません。Herdr の mise 設定が残ると再インストールされる
ため、事前に Rex 移行後の mise 設定に更新してください（Issue #70）。他の配布方法で
インストールした Herdr バイナリは対象外です。削除対象の設定ファイルを後で使う可能性が
ある場合は、実行前にバックアップしてください。
