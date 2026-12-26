# secret-push-guard

`git push` の直前に、送るコミットを [gitleaks](https://github.com/gitleaks/gitleaks) で調べ、API キーやパスワードらしいものがあれば push を止める git フック。AI が作ったコミットにも、手で作ったコミットにも効く。

## 用意するもの

gitleaks（8.30.1 で確認）。Mac なら `brew install gitleaks` で入る。

git は 2.35 以上が必要。

## 使い始める

まず、このリポジトリのフォルダで動作を確かめる。使い捨てのリポジトリを作って試すので、手元のリポジトリには影響しない。

```sh
sh secret-push-guard/test.sh
```

### すべてのリポジトリで使う（git 2.54 以上）

```sh
git config --global hook.secret-push-guard.command "$(pwd)/secret-push-guard/pre-push"
git config --global hook.secret-push-guard.event pre-push
```

リポジトリごとのフックがあれば、それも今までどおり動く。特定のリポジトリだけ外すときは、そこで `git config hook.secret-push-guard.enabled false` を実行する。

### 1つのリポジトリだけで使う

```sh
ln -s "$(pwd)/secret-push-guard/pre-push" 対象のリポジトリ/.git/hooks/pre-push
```

すでに `pre-push` がある場合や、husky などでフックの置き場所を変えている場合は、この方法では動かない。

## 止まったとき

ファイル名と行番号、コミットが表示される。値は `REDACTED` と伏せる。

- **本物だった**: コミットから取り除く。後のコミットで消しても履歴に残るので、コミットを作り直す。すでにどこかへ送っていたら、キーを無効にする。
- **誤検知だった**: その行の末尾に `gitleaks:allow` と書くか、表示された Fingerprint を `.gitleaksignore` に書く。

gitleaks がない、途中で失敗したなど、検査できなかったときも止まる。

## 調べる範囲

- 送り先にまだないコミットの、ファイルの差分、コミットメッセージ、タグの説明を調べる。
- 送信済みのコミットは調べない。過去の分は `gitleaks git` で調べられる。
- 見つけられるのは、gitleaks の標準ルールに合うものだけ。形に特徴のないパスワードは見落とすことがある。
- 個人名、会社名、社内の URL などは調べない。
- `git push --no-verify` を付けると、検査せずに送られる。
