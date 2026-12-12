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

# Print the fingerprint of key line `$1`, nothing when it is not a valid key.
function fingerprint() {
  ssh-keygen -lf /dev/stdin <<<"$1" 2>/dev/null | awk '{ print $2 }' || true
}

# `keys`: the keys this machine trusts. `revoked`: fingerprints of the
# account's other keys, removed here because earlier setups added every key.
revoked=""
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
  account=$(jq -r 'add // [] | .[].key' <<<"$registered") || die "Unexpected SSH key list from GitHub."
fi

trusted=""
if [ -n "$keys" ]; then
  while IFS= read -r key; do
    key_fingerprint=$(fingerprint "$key")
    [ -n "$key_fingerprint" ] || die "Invalid public key from GitHub."
    trusted+="$key_fingerprint"$'\n'
  done <<<"$keys"
fi
if [ -n "${account:-}" ]; then
  while IFS= read -r key; do
    key_fingerprint=$(fingerprint "$key")
    [ -n "$key_fingerprint" ] || die "Invalid public key from GitHub."
    if ! grep -qxF "$key_fingerprint" <<<"$trusted"; then revoked+="$key_fingerprint"$'\n'; fi
  done <<<"$account"
fi
[ -n "$keys" ] || [ -n "$revoked" ] || exit 0

umask 077
mkdir -p "$HOME/.ssh"
file="$HOME/.ssh/authorized_keys"
touch "$file"
# Serialize runs on the directory, because the file itself is replaced.
exec 9<"$HOME/.ssh"
flock 9
# Keep every line except the account's revoked keys, then add the missing
# trusted keys. Keys are matched by fingerprint, so local comments and
# options do not matter. The file is replaced in one step, so sshd never
# reads a partial file.
new=$(mktemp "$file.XXXXXX")
trap 'rm -f "$new"' EXIT
installed=""
while IFS= read -r line || [ -n "$line" ]; do
  line_fingerprint=$(fingerprint "$line")
  if [ -n "$line_fingerprint" ] && grep -qxF "$line_fingerprint" <<<"$revoked"; then continue; fi
  printf '%s\n' "$line" >>"$new"
  installed+="$line_fingerprint"$'\n'
done <"$file"
if [ -n "$keys" ]; then
  while IFS= read -r key; do
    key_fingerprint=$(fingerprint "$key")
    if ! grep -qxF "$key_fingerprint" <<<"$installed"; then
      printf '%s\n' "$key" >>"$new"
      installed+="$key_fingerprint"$'\n'
    fi
  done <<<"$keys"
fi
if ! cmp -s "$new" "$file"; then
  chmod 600 "$new"
  mv -f "$new" "$file"
fi
