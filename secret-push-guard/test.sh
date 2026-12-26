#!/bin/sh
# pre-push の動作確認。一時フォルダに使い捨てのリポジトリを作り、本物の git push で試す。
# 使い方: sh secret-push-guard/test.sh
# 偽のキーは実行のたびに作る（このファイルに書くと、フック自身に止められるため）。

set -u

hook=$(cd "$(dirname "$0")" && pwd)/pre-push
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

# 利用者の git 設定に左右されないようにする
export GIT_CONFIG_GLOBAL="$tmp/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name test
git config --global user.email test@example.com
git config --global init.defaultBranch main
git config --global advice.detachedHead false

random() { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$1"; }
key() { printf 'ghp_%s' "$(random 36)"; }

failed=0
n=0

# 新しいリポジトリを作って移動する。最初のコミットは送信済みにする。
setup() {
  n=$((n + 1))
  git init -q --bare "$tmp/remote$n.git"
  git init -q "$tmp/work$n"
  cd "$tmp/work$n" || exit 1
  git remote add origin "$tmp/remote$n.git"
  echo hello >README.md
  commit README.md "最初"
  git push -q origin main
  cp "$hook" .git/hooks/pre-push
}

commit() { git add -- "$1" && git commit -q -m "$2"; }

# $1 = stop か pass、$2 = 説明、残り = push のコマンド
expect() {
  want=$1 name=$2
  shift 2
  if "$@" >"$tmp/out" 2>&1; then got=pass; else got=stop; fi
  # 止まった理由がフックであることも確かめる
  if [ $got = stop ] && ! grep -q 'push を止めました' "$tmp/out"; then got=error; fi
  if [ $got = "$want" ]; then
    echo "ok   $name"
  else
    echo "NG   $name（期待: $want、結果: $got）"
    sed 's/^/     | /' "$tmp/out"
    failed=$((failed + 1))
  fi
}

echo "# 止まる場合"

setup
k=$(key)
echo "token = $k" >config.txt
commit config.txt "設定"
expect stop "ファイルにキーがある" git push origin main
if grep -q "$k" "$tmp/out"; then
  echo "NG   画面にキーの値が出ている"; failed=$((failed + 1))
else
  echo "ok   画面にキーの値を出さない"
fi

git rm -q config.txt && git commit -q -m "消す"
expect stop "後のコミットで消したが履歴に残っている" git push origin main

setup
git switch -q -c topic
echo "token = $(key)" >config.txt
commit config.txt "設定"
expect stop "新しいブランチにキーがある" git push -u origin topic
expect stop "URL を直接指定して送る" git push "$tmp/remote$n.git" topic

setup
echo a >a.txt
commit a.txt "接続キーは $(key) です"
expect stop "コミットメッセージにキーがある" git push origin main

setup
git tag -a v1 -m "キーは $(key)"
expect stop "タグの説明にキーがある" git push origin v1

setup
git switch -q -c side && echo side >f.txt && commit f.txt side
git switch -q main && echo main >f.txt && commit f.txt main
git merge -q side >/dev/null 2>&1
echo "token = $(key)" >f.txt
commit f.txt "マージ"
expect stop "マージのときに書き足した" git push origin main

setup
echo '*.dat -diff' >.gitattributes && commit .gitattributes 属性
echo "token = $(key)" >a.dat
commit a.dat "データ"
expect stop "差分を出さない設定のファイルにある" git push origin main

setup
git config color.ui always
git config diff.noprefix true
git config format.pretty oneline
git config log.showSignature true
echo "token = $(key)" >config.txt
commit config.txt "設定"
expect stop "git の表示設定を変えている" git push origin main

setup
echo a >a.txt && commit a.txt a
mkdir "$tmp/bin"
for c in sh git; do ln -s "$(command -v $c)" "$tmp/bin/$c"; done
expect stop "gitleaks が入っていない" env PATH="$tmp/bin" git push origin main

setup
echo 'こわれた設定 [' >.gitleaks.toml && commit .gitleaks.toml 設定
expect stop "gitleaks が途中で失敗した" git push origin main

echo "# 通る場合"

setup
echo 'token = "YOUR_TOKEN_HERE"' >config.example.txt
commit config.example.txt "設定の例"
expect pass "キーがない" git push origin main
expect pass "送るものがない" git push origin main

git switch -q -c topic
expect pass "新しいコミットのないブランチ" git push origin topic
expect pass "リモートのブランチを消す" git push origin --delete topic

setup
echo "token = $(key) # gitleaks:allow" >sample.txt
commit sample.txt "見本"
expect pass "gitleaks:allow を付けた行" git push origin main

setup
echo "token = $(key)" >old.txt
commit old.txt "昔のキー"
git push -q --no-verify origin main
echo b >b.txt && commit b.txt b
expect pass "送信済みのコミットにだけキーがある" git push origin main

echo
if [ $failed -eq 0 ]; then echo "すべて期待どおりです"; else echo "$failed 件が期待と違います"; exit 1; fi
