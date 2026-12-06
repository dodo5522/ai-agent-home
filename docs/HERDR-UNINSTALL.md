# Herdr 環境の撤去

Rex への移行後、通常の SSH シェルから作業します。Herdr の Pane 内でサービスを
停止すると、その接続も終了する可能性があります。以下は手動作業であり、この文書を
読むだけでは何も削除されません。Codex セッション、Herdr の session データ、タスク
状態、worktree と他のアプリの設定は残します。

## 事前確認

このリポジトリのホーム配置先では、一部の対象が Git 管理対象です。変更や未追跡
ファイルを失わないよう、対象と内容を確認し、必要な設定をバックアップしてください。

```bash
cd /home/takashi
git status --short --untracked-files=all
systemctl --user status herdr.service herdr-agents.service --no-pager
mise ls --installed herdr
command -v herdr || true
ls -ld ~/.config/herdr ~/.config/ai-agent-home ~/.codex/skills/herdr 2>/dev/null
```

存在しないコマンドやサービスは該当する手順を省略してください。実行者が Codex の
場合、削除する正確なパスと内容を利用者に提示し、明示的な承認を得てから削除します。

## サービスと mise

サービスが存在する場合、それぞれの状態を確認して停止・無効化します。

```bash
systemctl --user disable --now herdr-agents.service
systemctl --user disable --now herdr.service
```

サービスが存在しない場合、そのコマンドは省略します。mise でインストールされた
Herdr のバージョンを上記で確認し、不要なバージョンを指定して削除します。

```bash
mise uninstall herdr@VERSION
```

`VERSION` は確認したバージョンに置き換えます。複数ある場合は対象ごとに実行します。
`.config/mise/config.toml` に Herdr の指定が残る場合は、ローカル変更を確認した上で
その指定を削除してください。#70 の変更を取り込んだ後も、未コミットの設定が残って
いないか確認します。mise 以外の配布方法で導入したバイナリは、その導入元を確認して
個別に撤去してください。

## 設定と実行入口

次の対象について、実在、変更内容、Git 管理状態を個別に確認し、不要なものだけを
削除します。ディレクトリをまとめて削除しないでください。

- `~/.config/systemd/user/herdr.service`、`herdr-agents.service`
- `~/bin/herdr-task`、`herdr-task-state`、`herdr-agents`、`start-herdr-agents.sh`
- `~/.config/herdr/config.toml`、`~/.config/ai-agent-home/agents.toml` と `agents.toml.example`
- `~/.codex/skills/herdr/` 内の Herdr 専用 Skill ファイル
- `~/.codex/herdr-agent-state.sh` と、それを呼び出す `~/.codex/hooks.json` の Herdr 用設定

確認と承認を済ませたファイルは、例えば `rm -i -- ~/.config/herdr/config.toml` のように
パスを一つずつ指定し、表示される確認に応じて削除します。存在しないファイルは省略します。
`hooks.json` は他の hook を残して Herdr のエントリーだけ編集します。Git 管理対象の
ファイルを削除すると作業ツリーに変更が生じます。共有の `tools/herdr_*` ソース、
Herdr の session ファイルや `~/.local/state/ai-agent-home/` はこの手順では削除しません。
unit ファイルを削除した場合は `systemctl --user daemon-reload` を実行します。

最後に `systemctl --user status herdr.service herdr-agents.service --no-pager`、
`mise ls --installed herdr`、`command -v herdr` と `git status --short` を確認します。
サービスやコマンドが存在しない場合は、これらの確認コマンドが非ゼロで終了することがあります。
