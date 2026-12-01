# SSH鍵とGit署名

GitHubへのSSH認証とGit署名には [secure-enclave-key](https://github.com/x-ryoppippi/secure-enclave-key) を使用する。鍵はSecure Enclave内で生成され、取り出せない。

```text
secure-enclave-key (~/.ssh/id_enclave_key)
  -> GitHub SSH Authentication
  -> Git Signing (secure-enclave-key-git-sign)
```

設定ファイルと役割は次のとおり。いずれも mise bootstrap がリンクする。

- `config/secure-enclave-key/config.json`: 鍵の定義とGitHub登録。`secure-enclave-key apply` が読む。
- `config/ssh/config`: `apply` が書き出す `~/.ssh/secure-enclave-key/config` を `Include` する。
- `config/git/darwin.gitconfig`: 署名鍵と `gpg.ssh.program` を指定する。Git設定はdotfilesで管理するため、`config.json` には `signingIdentity` を書かない。

鍵のスタブ（`~/.ssh/id_enclave_key`）と公開鍵はマシンごとの生成物なので、dotfilesに入れない。

## 初回セットアップ

1. mise bootstrap を適用し、secure-enclave-key をインストールして設定をリンクする。
2. `apply` で鍵を作成し、GitHubへAuthentication keyとSigning keyとして登録する（`gh` の認証が必要）。
3. 公開鍵から `~/.ssh/allowed_signers` を作成する。

```bash
cd ~/.dotfiles
mise bootstrap --yes

secure-enclave-key doctor
secure-enclave-key apply --dry-run
secure-enclave-key apply

printf '%s %s\n' "$(git config --global --includes --get user.email)" "$(cat ~/.ssh/id_enclave_key.pub)" > ~/.ssh/allowed_signers
```

`~/.ssh/config` はシンボリックリンクなので、`apply` は書き換えずに追記すべき行を表示するだけになる。必要な `Include` は `config/ssh/config` に入っている。

SSH認証を確認する。

```bash
ssh -T git@github.com
```

Git署名を確認する。

```bash
git commit --allow-empty -m 'test signing'
git log --show-signature -1
```

## 新しいMacへの移行

鍵はSecure Enclaveから取り出せないため、Macごとに新しい鍵を作る。

```text
mise をインストール
  -> dotfilesをHTTPSでclone
  -> mise bootstrap --yes
  -> secure-enclave-key apply（鍵生成とGitHub登録）
  -> ~/.ssh/allowed_signers を作成
  -> SSH認証とGit署名を確認
```
