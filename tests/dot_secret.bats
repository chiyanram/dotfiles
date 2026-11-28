#!/usr/bin/env bats
# dot secret (#192) — runs against a stubbed `security`, never the real Keychain.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)"
  SANDBOX="$(mktemp -d)"
  export HOME="$SANDBOX/home"
  export XDG_CONFIG_HOME="$HOME/.config"
  export TERM=dumb
  export KC="$SANDBOX/keychain" ARGV_LOG="$SANDBOX/argv.log"
  mkdir -p "$HOME" "$KC" "$SANDBOX/bin"
  REGISTRY="$XDG_CONFIG_HOME/dotfiles/secrets"
  SECRET="$REPO/bin/dot-secret"

  # Fake Keychain: one file per account. Like the real tool, `add … -w` (with
  # -w last) reads the value from the prompt — here, stdin.
  cat >"$SANDBOX/bin/security" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$ARGV_LOG"
cmd="$1"; shift
acct=""
while [[ $# -gt 0 ]]; do
  case "$1" in -a) acct="$2"; shift 2 ;; *) shift ;; esac
done
case "$cmd" in
  add-generic-password)
    IFS= read -r v1 || exit 1
    IFS= read -r v2 || exit 1
    [[ "$v1" == "$v2" ]] || exit 1
    printf '%s' "$v1" >"$KC/$acct" ;;
  find-generic-password) [[ -f "$KC/$acct" ]] || exit 44; cat "$KC/$acct"; echo ;;
  delete-generic-password) [[ -f "$KC/$acct" ]] || exit 44; rm "$KC/$acct" ;;
esac
STUB
  chmod +x "$SANDBOX/bin/security"
  export PATH="$SANDBOX/bin:$PATH"
}

teardown() { [[ -n "${SANDBOX:-}" && -d "$SANDBOX" ]] && rm -rf "$SANDBOX"; }

@test "set stores the value and registers the name" {
  run "$SECRET" set OPENAI_API_KEY <<<$'sk-abc\nsk-abc'
  [ "$status" -eq 0 ]
  [ "$(cat "$KC/OPENAI_API_KEY")" = "sk-abc" ]
  [ "$(cat "$REGISTRY")" = "OPENAI_API_KEY" ]
}

@test "set never passes the value as an argument" {
  "$SECRET" set OPENAI_API_KEY <<<$'sk-abc\nsk-abc'
  ! grep -q "sk-abc" "$ARGV_LOG"
  grep -q -- "-w$" "$ARGV_LOG"
}

@test "set fails and registers nothing when the two values differ" {
  run "$SECRET" set OPENAI_API_KEY <<<$'sk-abc\nsk-xyz'
  [ "$status" -ne 0 ]
  [ ! -f "$REGISTRY" ]
}

@test "set twice keeps one registry line" {
  "$SECRET" set OPENAI_API_KEY <<<$'a\na'
  "$SECRET" set OPENAI_API_KEY <<<$'b\nb'
  [ "$(cat "$REGISTRY")" = "OPENAI_API_KEY" ]
  [ "$(cat "$KC/OPENAI_API_KEY")" = "b" ]
}

@test "registry is private (mode 600)" {
  "$SECRET" set OPENAI_API_KEY <<<$'a\na'
  [ "$(stat -f '%Lp' "$REGISTRY" 2>/dev/null || stat -c '%a' "$REGISTRY")" = "600" ]
}

@test "set rejects an invalid name" {
  run "$SECRET" set 'BAD-NAME'
  [ "$status" -ne 0 ]
  [ ! -f "$REGISTRY" ]
}

@test "get prints the value; missing name fails" {
  "$SECRET" set OPENAI_API_KEY <<<$'sk-abc\nsk-abc'
  run "$SECRET" get OPENAI_API_KEY
  [ "$status" -eq 0 ]
  [ "$output" = "sk-abc" ]
  run "$SECRET" get NOPE_KEY
  [ "$status" -ne 0 ]
}

@test "env prints a safely quoted export that round-trips through eval" {
  printf '%s\n%s\n' 'sk a"b$c' 'sk a"b$c' | "$SECRET" set OPENAI_API_KEY
  run "$SECRET" env
  [ "$status" -eq 0 ]
  [[ "$output" == "export OPENAI_API_KEY="* ]]
  eval "$output"
  [ "$OPENAI_API_KEY" = 'sk a"b$c' ]
}

@test "env round-trips through zsh eval (the .zshrc loader path)" {
  command -v zsh >/dev/null || skip "zsh not installed"
  printf '%s\n%s\n' 'sk a"b$c' 'sk a"b$c' | "$SECRET" set OPENAI_API_KEY
  run zsh -fc 'eval "$("$1" env)"; print -r -- "$OPENAI_API_KEY"' zsh "$SECRET"
  [ "$output" = 'sk a"b$c' ]
}

@test "env skips a registered name that is missing from the Keychain" {
  "$SECRET" set OPENAI_API_KEY <<<$'a\na'
  printf 'GONE_KEY\n' >>"$REGISTRY"
  run "$SECRET" env
  [ "$status" -eq 0 ]
  [ "$output" = "export OPENAI_API_KEY=a" ]
}

@test "env is silent and succeeds without security (day 0 / Linux)" {
  "$SECRET" set OPENAI_API_KEY <<<$'a\na'
  # A PATH with the tools the script needs but no `security` (real or stub).
  local t nosec="$SANDBOX/nosec"
  mkdir -p "$nosec"
  for t in env bash dirname grep tput mkdir chmod mv mktemp cat; do
    ln -s "$(command -v "$t")" "$nosec/$t"
  done
  PATH="$nosec" run "$SECRET" env
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "rm deletes the value and the registry line" {
  "$SECRET" set OPENAI_API_KEY <<<$'a\na'
  "$SECRET" set OTHER_KEY <<<$'b\nb'
  run "$SECRET" rm OPENAI_API_KEY
  [ "$status" -eq 0 ]
  [ ! -f "$KC/OPENAI_API_KEY" ]
  [ "$(cat "$REGISTRY")" = "OTHER_KEY" ]
}

@test "list marks stored and missing names" {
  "$SECRET" set OPENAI_API_KEY <<<$'a\na'
  printf 'GONE_KEY\n' >>"$REGISTRY"
  run "$SECRET" list
  [ "$status" -eq 0 ]
  [[ "$output" == *"OPENAI_API_KEY"* ]]
  [[ "$output" == *"GONE_KEY (missing from Keychain)"* ]]
}

@test "wizard defaults the name to OPENAI_API_KEY" {
  run "$SECRET" <<<$'\nsk-abc\nsk-abc'
  [ "$status" -eq 0 ]
  [ "$(cat "$KC/OPENAI_API_KEY")" = "sk-abc" ]
}
