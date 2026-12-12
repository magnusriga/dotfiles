#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Machine names and access choices live in the private dotfiles configuration.
# A failed lookup must never widen the set of keys imported on this machine.
policy=$(doppler secrets get SSH_TRUSTED_PEERS --plain --project dotfiles --config prd) ||
  die "Could not read SSH_TRUSTED_PEERS from Doppler."
host=$(uname -n)
peers=$(jq -cer --arg host "$host" '
  if type == "object" and all(.[]; type == "array" and all(.[]; type == "string" and length > 0))
  then .[$host] // "all"
  else error("expected a map of hostnames to lists of GitHub key titles")
  end
' <<<"$policy") || die "Invalid SSH_TRUSTED_PEERS setting."

if [ "$peers" = "all" ]; then
  login=$(gh api --hostname github.com user --jq .login)
  keys=$(curl -fsS "https://github.com/$login.keys")
else
  registered=$(gh api --hostname github.com --paginate --slurp user/keys)
  keys=$(jq -r --argjson peers "$peers" '
    add as $keys | $peers[] as $title |
    [$keys[] | select(.title == $title)] |
    if length == 1 then .[0].key else error("expected one registered key per trusted peer") end
  ' <<<"$registered") || die "Check the trusted peer titles against the SSH keys on GitHub."
fi

[ -n "$keys" ] || exit 0
while IFS= read -r key; do
  ssh-keygen -lf /dev/stdin <<<"$key" >/dev/null || die "Invalid public key from GitHub."
done <<<"$keys"

umask 077
mkdir -p "$HOME/.ssh"
file="$HOME/.ssh/authorized_keys"
touch "$file"
chmod 600 "$file"
# Serialize imports and recognize keys even when their local comment differs.
exec 9>>"$file"
flock 9
installed=$(ssh-keygen -lf "$file" 2>/dev/null | awk '{ print $2 }' || true)
while IFS= read -r key; do
  fingerprint=$(ssh-keygen -lf /dev/stdin <<<"$key" | awk '{ print $2 }')
  if ! grep -qxF "$fingerprint" <<<"$installed"; then
    if [ -s "$file" ] && [ "$(tail -c 1 "$file" | wc -l)" -eq 0 ]; then printf '\n' >&9; fi
    printf '%s\n' "$key" >&9
    installed+=$'\n'"$fingerprint"
  fi
done <<<"$keys"
