# ai-agent-home

Ubuntu Server VM 上で Herdr を常時稼働させ、VM の再起動後に Herdr と
Codex セッションを自動復旧するためのホームディレクトリテンプレートです。

## 対応環境

- Ubuntu Server
- ユーザー名 `takashi`、配置先 `/home/takashi`
- `takashi` ユーザーが `sudo` を利用可能（root での実行は非対応）
- インターネット接続

インストーラは Ubuntu 専用です。認証情報や秘密鍵は安全のため自動生成・配置しません。

## 自動インストールされるもの

[`install.sh`](install.sh) は次の依存関係をまとめてインストールします。

- Ubuntu パッケージ: `build-essential`、`ca-certificates`、`curl`、`git`、
  `jq`、`gh`、`util-linux`（`flock` を含む）、BlenderのOpenGL/X11ランタイム
  (`libgl1`、`libsm6`、`libx11-6` など)
- Tailscale
- mise管理のBlender 5.2.2
- `.config/mise/config.toml` に固定された Claude Code、Codex CLI、Herdr、Node.js、Python、uv
- `bin/get-github-app-token.py` が使用する Python パッケージ `PyJWT[crypto]`

既に存在する Tailscale と mise は再インストールしません。`apt-get`、
`mise install`、`pip install` は再実行しても安全な形で呼び出します。

## インストール方法

リポジトリのルートで、通常のログインユーザーとして実行します。スクリプト全体を
`sudo` で実行する必要はありません。必要なシステム操作だけが `sudo` を使用します。

```bash
./install.sh
```

実際に変更する前に処理内容を確認するには、dry-run を使用します。

```bash
./install.sh --dry-run
```

mise を現在の Bash セッションで有効化します。

```bash
eval "$(~/.local/bin/mise activate bash)"
```

新しいシェルでも自動的に有効化する場合は、同じ行を `~/.bashrc` に追加してください。

## 手動設定

### Tailscale の接続

```bash
sudo tailscale up
```

表示された URL を開き、対象の tailnet に端末を登録します。

### Codex と Herdr の認証・連携

```bash
codex login
herdr integration install codex
```

各コマンドの案内に従って認証してください。

### GitHub App の設定

`.config/github-app/config` に GitHub App の Client ID と Installation ID を設定し、
秘密鍵を `.config/github-app/private-key.pem` に配置します。その後、設定ディレクトリと
秘密鍵の権限を制限します。

```bash
chmod 700 ~/.config/github-app
chmod 600 ~/.config/github-app/config ~/.config/github-app/private-key.pem
```

秘密鍵は Git に追加しないでください。

```text
GITHUB_APP_CLIENT_ID=<client-id>
GITHUB_APP_INSTALLATION_ID=<installation-id>
```

### Rex personal server

```bash
rex server install
rex version
```

インストーラが上記の personal server 設定を実行します。ログアウト後も稼働させる設定と
接続方法は [Rex の Linux インストール手順](https://www.superlogical.com/rex/docs/linux/installation) を参照してください。
既存 Herdr 環境の撤去と作業手順の移行は別途対応します。以下の Herdr 文書は移行前の環境向けです。

### Blender batch modeling

Blender標準CLIでバックグラウンド実行します。MCPサーバーやGUIは不要です。
`.codex/skills/blender-modeling/SKILL.md` を `$blender-modeling` で利用できます。
作品の最終版Pythonスクリプト、`.blend`、確認画像、実行メモを一組として保存します。
Google Driveへの転送は既存の `bin/google-drive-uploader` を利用します。
[Blender Skill運用手順](docs/BLENDER-SKILL.md) に実行・保存・移行手順を記載しています。

### Issue 作業手順

Issue ごとの task root と worktree の作成、レビュー中の保持、マージ後の安全な
片付けは [共通手順](.codex/AGENTS.md) に従います。Herdr は必要ありません。

## インストール確認

```bash
jq --version
gh --version
flock --version
tailscale version
blender --version
blender --background --factory-startup --python-expr 'print("BLENDER_HEADLESS_OK")'
mise current
mise exec python -- python -c 'import jwt; print(jwt.__version__)'
```

Herdr の稼働状態は次のコマンドで確認できます。

```bash
systemctl --user status herdr.service herdr-agents.service
```

## 更新と再実行

`.config/mise/config.toml` のバージョンを変更した後は、`./install.sh` を再実行して
ください。固定済みツールと Python パッケージが現在の定義に合わせて更新されます。

eMudhra CA 事案に伴う mise 管理ツールのみの更新判断と個別の導入・確認手順は
[専用手順](docs/MISE-EMUDHRA-2026-10.md)を参照してください。

## トラブルシューティング

- `unsupported operating system` と表示される場合、Ubuntu 上で実行してください。
- `sudo is required` と表示される場合、`sudo` を導入してログインユーザーで実行してください。
- mise のコマンドが見つからない場合、上記の `mise activate bash` を実行するか、
  `~/.local/bin` を `PATH` に追加してください。
- インストール前の確認には `./install.sh --dry-run` を使用してください。

## テスト

### Google Driveへの成果物アップロード

Google CloudでDrive APIを有効化し、デスクトップアプリ用OAuthクライアントのJSONを
`~/.config/google-drive/credentials.json` に置いてください。ディレクトリは700、JSONは600にし、
このファイルをGitへ追加しないでください。

```bash
mkdir -p -m 700 ~/.config/google-drive
chmod 600 ~/.config/google-drive/credentials.json
bin/google-drive-uploader auth
bin/google-drive-uploader status
bin/google-drive-uploader upload --folder-name ARTIFACT_NAME --parent-folder-id PARENT_FOLDER_ID FILE...
```

`auth` はブラウザーで同意するためのURLを表示します。`upload` は再開可能アップロードを使い、
最初に成果物名の新規フォルダを作成し、そのIDへファイルをアップロードします。完了後に
Driveからファイル名とサイズを読み戻して検証します。共有設定は変更しません。
同名フォルダやファイルは再利用・上書きしません。部分成功時は表示されたフォルダIDを
使って未送信ファイルだけを `--folder-id` で再送します。
既存フォルダーへの移動にも対応するため、OAuthスコープは `drive` を使用します。
credentials、token、secret、private-keyを含む名前のファイルと、`.pem`、`.key`、`.p12`、`.pfx`ファイルは、
明示的に指示されてもアップロードを拒否します。

<a id="google-drive-ssh-auth"></a>

**SSH接続先でのGoogle Drive認証**

サーバー上で認証処理を実行し、手元のPCのブラウザーでログインする場合は、
次の手順でlocalhostへの認証コールバックをSSHトンネル経由でサーバーへ戻します。

1. サーバー上で `bin/google-drive-uploader auth --port 8080` を実行します。
   エージェントがすでに認証待ちの場合は、二重起動せず、その認証URLとポートを使います。
2. 手元のPCのターミナルで次を実行します。`USER@SSH_HOST` は実際のSSH接続先に
   置き換えてください。エージェントが接続先を把握している場合は置換済みのコマンドを案内します。

   ```bash
   ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:8080:127.0.0.1:8080 USER@SSH_HOST
   ```

3. SSH接続を開いたまま、表示された認証URLを手元のブラウザーで開き、
   アップロード先として指定したGoogleアカウントでログイン・同意します。
4. 認証完了後、サーバー上で `bin/google-drive-uploader status` を実行してアカウントを確認します。
   転送用ターミナルは `Ctrl+C` で終了できます。

ポート8080が使用中の場合は、利用可能なポートで `auth --port PORT` を起動し直し、
SSHコマンドの転送元・転送先の両ポートもその番号に合わせます。
再起動後は新しく表示された認証URLを使ってください。
認可コードやトークンをチャットへ貼り付ける必要はありません。

インストーラの非破壊モードと、インストール成果物のスモークテストは次のコマンドで検証できます。

```bash
./tests/install_test.sh
bash tests/issue_workflow_test.sh
```
