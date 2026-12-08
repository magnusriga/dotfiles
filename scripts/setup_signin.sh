#!/usr/bin/env bash

# ==========================================================
# Guided sign-ins, then everything that needs them:
# SSH key on GitHub, private repositories, Google Drive, the work repository.
#
# - Belongs in the desktop session, after the reboot that ends `bootstrap.sh`:
#   it needs a browser, the keyring, the SSH agent and group `docker`.
#   The first Hyprland login opens it by itself (`hypr/scripts/signin.sh`),
#   and keeps doing so at each login until everything is done.
# - Safe to run at any time: `~/dotfiles/scripts/setup_signin.sh`.
#   Everything already done is skipped. Ctrl-C skips the current sign-in.
# - Without a terminal nothing is asked, the script only reports what is left.
# - No credential is read from or written to this repository.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Doppler: never ask to install an update in the middle of a step.
export DOPPLER_ENABLE_VERSION_CHECK=false

# A failed or skipped sign-in must not stop the others.
set +e
trap - ERR
# Ctrl-C ends the sign-in command that is running, not this script.
trap 'echo; echo "(skipped)"' INT

INTERACTIVE=false
if [ -t 0 ] && [ -t 1 ]; then
  INTERACTIVE=true
fi

# Every step below needs the network: wait for it instead of failing through them.
function online() {
  curl -fsS -o /dev/null --max-time 5 https://github.com 2>/dev/null
}
if ! online; then
  if [ "$INTERACTIVE" != true ]; then
    echo "No network connection, nothing can be signed in to. Connect, then run: $0"
    exit 1
  fi
  log "No network connection yet."
  echo "Connect now: Wi-Fi from the network applet in the bar, or \`nmtui\` in another terminal."
  echo "Waiting, the sign-ins start by themselves once the connection is up (Ctrl-C to stop)."
  trap 'echo; exit 1' INT
  until online; do
    read -r -t 3 _ </dev/tty || true
  done
  trap 'echo; echo "(skipped)"' INT
fi

# Open the browser without waiting for it.
# - gh, Doppler, Terraform and Docker open the browser with `xdg-open` or `$BROWSER`
#   and wait for that command to end before they check for the approval or ask for the
#   token. When no browser window is open yet, as right after login, that command
#   is the browser itself and only ends when the browser is closed: the terminal
#   then sat still after the approval in the browser.
# - A stand-in `xdg-open`, first in `PATH` and named in `BROWSER`, starts the
#   real one in a session of its own and returns at once. In its own session the
#   browser also stays open when Ctrl-C skips a sign-in.
REAL_XDG_OPEN=$(command -v xdg-open || true)
SETSID=$(command -v setsid || true)
# Without the folder nothing changes: an empty one would put the current folder in `PATH`.
if [ -n "$REAL_XDG_OPEN" ] && [ -n "$SETSID" ] &&
  BROWSER_SHIM_DIR=$(mktemp -d "$XDG_RUNTIME_DIR/signin-browser.XXXXXX") && [ -d "$BROWSER_SHIM_DIR" ]; then
  trap 'rm -rf "$BROWSER_SHIM_DIR"' EXIT
  # The real `xdg-open`, and the browser it starts, get `PATH`, `BROWSER` and
  # `GH_BROWSER` as this script started with them, so nothing points at the stand-in.
  shim_env=(PATH="$PATH")
  for var in BROWSER GH_BROWSER; do
    if [ -n "${!var+set}" ]; then shim_env+=("$var=${!var}"); else shim_env=(-u "$var" "${shim_env[@]}"); fi
  done
  {
    echo '#!/usr/bin/env bash'
    printf 'exec env'
    printf ' %q' "${shim_env[@]}" "$SETSID" -f "$REAL_XDG_OPEN"
    printf ' "$@" </dev/null >/dev/null 2>&1\n'
  } >"$BROWSER_SHIM_DIR/xdg-open"
  unset shim_env var
  chmod +x "$BROWSER_SHIM_DIR/xdg-open"
  export PATH="$BROWSER_SHIM_DIR:$PATH"
  # `BROWSER`: Python tools such as `aws login`. `GH_BROWSER`: wins over gh's own setting.
  export BROWSER="$BROWSER_SHIM_DIR/xdg-open" GH_BROWSER="$BROWSER_SHIM_DIR/xdg-open"
fi

# Written once nothing is left, read by `hypr/scripts/signin.sh`.
DONE_MARKER="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/signin-done"

# What is still open at the end. Only `REMAINING` makes the terminal open again
# at the next login: the sign-ins every day's work needs. `OPTIONAL_REMAINING`
# holds the ones only some work needs, they are offered once and listed.
REMAINING=()
OPTIONAL_REMAINING=()

# Sign in to one service.
# - `$1`: Name shown to the user.
# - `$2`: Command that succeeds when already signed in.
# - `$3`: Command that signs in.
# - `$4`: `optional` for a sign-in only some work needs.
function sign_in() {
  local name="$1" check="$2" login="$3"
  if eval "$check" &>/dev/null; then
    echo "[done] $name"
    return 0
  fi
  if [ "$INTERACTIVE" = true ]; then
    log "Sign in: $name"
    if eval "$login" && eval "$check" &>/dev/null; then
      echo "[done] $name"
      return 0
    fi
  fi
  echo "[open] $name"
  if [ "${4:-}" = "optional" ]; then
    OPTIONAL_REMAINING+=("$name: $login")
  else
    REMAINING+=("$name: $login")
  fi
  return 1
}

function github_ssh_works() {
  # GitHub closes the connection with exit code 1 after greeting an authenticated key.
  # `BatchMode`: never prompt here, a key with a passphrase is served by the SSH agent.
  local greeting
  greeting=$(ssh -o BatchMode=yes -T git@github.com 2>&1)
  grep -q 'successfully authenticated' <<<"$greeting"
}

# Print the fingerprint of public key line `$1`, nothing when it is not a valid key.
function key_fingerprint() {
  [ -n "$1" ] || return 0
  ssh-keygen -l -f /dev/stdin <<<"$1" 2>/dev/null | awk '{ print $2 }'
}

# True when rclone remote `$1` exists and holds a sign-in token.
function rclone_remote_exists() {
  local token
  token=$(rclone config dump 2>/dev/null | jq -r --arg remote "$1" '.[$remote].token // empty')
  [ -n "$token" ]
}

# ==========================================================
# 1. GitHub: CLI sign-in, then a new SSH key for this machine.
# ==========================================================
# `admin:public_key`: upload the SSH key. `read:packages`: pull from `ghcr.io`.
if sign_in "GitHub CLI" "gh auth status --hostname github.com" \
  "gh auth login --hostname github.com --git-protocol ssh --web --skip-ssh-key --scopes admin:public_key,read:packages"; then

  if ! github_ssh_works && [ "$INTERACTIVE" = true ]; then
    # GitHub's host keys, fetched over the authenticated HTTPS API.
    if ! ssh-keygen -F github.com &>/dev/null; then
      gh api meta --jq '.ssh_keys[] | "github.com \(.)"' >>"$HOME/.ssh/known_hosts"
    fi
    # A new key per machine, `ssh-keygen` asks for its passphrase.
    [ -f "$HOME/.ssh/id_ed25519" ] || ssh-keygen -t ed25519 -f "$HOME/.ssh/id_ed25519" -C "$(id -un)@$HOSTNAME"
    # Hand the key to the SSH agent (`gcr-ssh-agent` in the desktop session).
    if [ "$DISTRO" = "arch" ]; then
      # A signature makes `gcr-ssh-agent` load the key through its own prompt, the
      # only path that saves the passphrase in the keyring. Plain `ssh-add` asks in
      # the terminal and saves nothing.
      echo "In the SSH key prompt, select 'Automatically unlock this key whenever I’m logged in'."
      echo "If the prompt closes and sign-in stalls after a mistyped passphrase, run this in a second terminal to reopen the prompt:"
      echo "  secret-tool clear unique \"ssh-store:\$HOME/.ssh/id_ed25519\""
      ssh-add -T "$HOME/.ssh/id_ed25519.pub"
    else
      ssh-add "$HOME/.ssh/id_ed25519"
    fi
    # Tokens from an older sign-in lack the scope to upload keys.
    gh ssh-key add "$HOME/.ssh/id_ed25519.pub" --title "$HOSTNAME" ||
      { gh auth refresh --hostname github.com --scopes admin:public_key && gh ssh-key add "$HOME/.ssh/id_ed25519.pub" --title "$HOSTNAME"; }
  fi

  # sshd: authorise every SSH key of the GitHub account, so the other machines
  # whose key is registered there can log in here. Keys already present are kept.
  # The keys of an account are public: https://github.com/<login>.keys
  touch "$HOME/.ssh/authorized_keys"
  chmod 600 "$HOME/.ssh/authorized_keys"
  if github_login=$(gh api user --jq .login) && github_keys=$(curl -fsS "https://github.com/$github_login.keys"); then
    while IFS= read -r key; do
      # Only a line that is a valid public key is ever written.
      if [ -n "$(key_fingerprint "$key")" ] && ! grep -qxF "$key" "$HOME/.ssh/authorized_keys"; then
        echo "$key" >>"$HOME/.ssh/authorized_keys"
      fi
    done <<<"$github_keys"
  else
    echo "[open] SSH keys from GitHub"
    REMAINING+=("SSH keys from GitHub could not be fetched, nothing was added to ~/.ssh/authorized_keys: re-run $0")
  fi
fi

if github_ssh_works; then
  echo "[done] GitHub SSH key"
  # The dotfiles were cloned over HTTPS: push over SSH from now on.
  origin=$(git -C "$DOTFILES_DIR" remote get-url origin 2>/dev/null)
  case "$origin" in
  https://github.com/*) git -C "$DOTFILES_DIR" remote set-url origin "git@github.com:${origin#https://github.com/}" ;;
  esac
else
  echo "[open] GitHub SSH key"
  REMAINING+=("GitHub SSH key: needs the GitHub CLI sign-in and, for a key with a passphrase, the SSH agent of the desktop session")
fi

# sshd with password login still on (effective setting): it was on before the setup, so it is only
# turned off here, by you, and only when a key of another machine is authorised
# (this machine's own key does not let you in from anywhere else).
# Password or keyboard-interactive: any login without a key.
if ! sshd_settings=$(sshd_effective_settings 2>&1); then
  echo "[open] SSH password login"
  REMAINING+=("SSH password login could not be checked (\`sshd -T\` failed): run sudo sshd -T, then re-run $0")
elif grep -qiE '^(passwordauthentication|kbdinteractiveauthentication) yes$' <<<"$sshd_settings"; then
  # Fingerprints of the valid keys in `authorized_keys` (comments and broken
  # lines do not count) that are not one of this machine's own keys.
  own_keys=$(cat "$HOME"/.ssh/*.pub 2>/dev/null | while IFS= read -r line; do key_fingerprint "$line"; done)
  other_keys=$(while IFS= read -r line; do key_fingerprint "$line"; done <"$HOME/.ssh/authorized_keys" 2>/dev/null | grep -vxF -e "$own_keys" -e "")
  if [ -z "$other_keys" ]; then
    echo "[open] SSH password login"
    REMAINING+=("SSH password login is still on (it was on before the setup) and no key of another machine is authorised: add that machine's key to GitHub, then re-run $0")
  elif [ "$INTERACTIVE" = true ]; then
    log "SSH password login is still on (it was on before the setup)."
    echo "Keys of other machines authorised: $(wc -l <<<"$other_keys"). If you are connected over SSH, make sure one of them is the key of the machine you are on."
    answer=""
    read -r -p "Turn password login off now? [y/N] " answer
    case "$answer" in
    y | Y) bash "$SCRIPTS_DIR/setup_sshd.sh" --key-only || REMAINING+=("SSH password login: bash $SCRIPTS_DIR/setup_sshd.sh --key-only") ;;
    *) REMAINING+=("SSH password login is still on. Turn it off with: bash $SCRIPTS_DIR/setup_sshd.sh --key-only") ;;
    esac
  else
    echo "[open] SSH password login"
    REMAINING+=("SSH password login is still on. Turn it off with: bash $SCRIPTS_DIR/setup_sshd.sh --key-only")
  fi
fi

# ==========================================================
# 2. Secrets, cloud and infrastructure.
# ==========================================================
# No questions in front of the sign-in: `--no-check-version` (install the update?)
# and `--yes` (open the browser?). Doppler's own prompts do not react to Ctrl-C.
sign_in "Doppler" "doppler me" "doppler login --no-check-version --yes --scope /"

# AWS (infrastructure and e-mail work, the agents' AWS tools): browser-based sessions, no static keys.
if command -v aws >/dev/null; then
  for profile in default nfront; do
    [ -n "$(aws configure get region --profile "$profile" 2>/dev/null)" ] || aws configure set region eu-central-1 --profile "$profile"
    sign_in "AWS ($profile)" "aws sts get-caller-identity --profile $profile" "aws login --profile $profile" optional
  done
fi

# HCP Terraform: infrastructure work in ~/nfront.
sign_in "HCP Terraform" "jq -e '.credentials[\"app.terraform.io\"]' $HOME/.terraform.d/credentials.tfrc.json" "terraform login" optional

# Docker registries (pull limits on Docker Hub, private images on ghcr.io): the daemon checks the credentials.
if docker info &>/dev/null; then
  sign_in "Docker Hub" "jq -e '.auths | has(\"https://index.docker.io/v1/\")' $HOME/.docker/config.json" "docker login" optional
  sign_in "GitHub Container Registry" "jq -e '.auths | has(\"ghcr.io\")' $HOME/.docker/config.json" \
    "gh auth token | docker login ghcr.io --username \"\$(gh api user --jq .login)\" --password-stdin" optional
else
  echo "[open] Docker"
  OPTIONAL_REMAINING+=("Docker: the daemon is not reachable for $(id -un). Reboot (service and group \`docker\` apply from then on), then re-run $0")
fi

# ==========================================================
# 3. AI coding agents.
# ==========================================================
sign_in "Claude Code" "claude auth status" "claude auth login"
sign_in "Codex" "codex login status" "codex login"

# AWS agent skills and the AWS MCP server, for every agent found on this machine.
# https://docs.aws.amazon.com/agent-toolkit/latest/userguide/aws-cli.html
if [ ! -d "$HOME/.claude/skills/aws-cdk" ] && aws sts get-caller-identity --profile nfront &>/dev/null; then
  aws configure agent-toolkit --yes --region us-east-1 --profile nfront ||
    REMAINING+=("AWS agent skills: aws configure agent-toolkit --yes --region us-east-1 --profile nfront")
fi

# ==========================================================
# 4. Google Drive: rclone remotes `personal` (My Drive of the personal account)
#    and `nfront-shared` (shared drive of the work account), mounted by
#    `rclone-mount@<remote>.service`.
# ==========================================================
# Sign-in is browser-only. rclone's built-in Google client is being retired
# (https://rclone.org/drive/#making-your-own-client-id), so each remote uses its
# own OAuth client, read from Doppler project `dotfiles` (`RCLONE_<REMOTE>_CLIENT_ID`
# and `..._CLIENT_SECRET`). Nothing is typed: without Doppler the remote is reported as open.
# Only a remote with a token counts as done.
for remote in personal nfront-shared; do
  if ! rclone_remote_exists "$remote"; then
    # The Google sign-in is answered by a browser on this machine.
    if [ "$INTERACTIVE" != true ] || [ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]; then
      echo "[open] Google Drive ($remote)"
      REMAINING+=("Google Drive ($remote): run $0 in a terminal of the desktop session")
      continue
    fi
    log "Sign in: Google Drive ($remote)"
    secret_prefix="RCLONE_$(tr 'a-z-' 'A-Z_' <<<"$remote")"
    drive_client_id=$(doppler secrets get "${secret_prefix}_CLIENT_ID" --plain --no-check-version --project dotfiles --config prd 2>/dev/null)
    drive_client_secret=$(doppler secrets get "${secret_prefix}_CLIENT_SECRET" --plain --no-check-version --project dotfiles --config prd 2>/dev/null)
    if [ -z "$drive_client_id" ] || [ -z "$drive_client_secret" ]; then
      echo "[open] Google Drive ($remote)"
      if doppler me &>/dev/null; then
        REMAINING+=("Google Drive ($remote): Doppler project dotfiles, config prd, has no ${secret_prefix}_CLIENT_ID and ${secret_prefix}_CLIENT_SECRET. Add them there, then re-run $0")
      else
        REMAINING+=("Google Drive ($remote): sign in to Doppler first (it holds the Google client for rclone), then re-run $0")
      fi
      continue
    fi
    # The remote is written to rclone's config file directly, so the client
    # secret never appears on a command line. `rclone config reconnect` then
    # runs the Google sign-in in the browser.
    rclone config delete "$remote" 2>/dev/null # Half-written by an interrupted run.
    rclone_config=$(rclone config file | tail -n 1)
    mkdir -p "$(dirname "$rclone_config")"
    (
      umask 077
      printf '\n[%s]\ntype = drive\nscope = drive\nclient_id = %s\nclient_secret = %s\n' \
        "$remote" "$drive_client_id" "$drive_client_secret" >>"$rclone_config"
    )
    unset drive_client_id drive_client_secret
    echo "A browser opens: choose the account that holds '$remote'."
    if ! rclone config reconnect "$remote:" --auto-confirm; then
      rclone config delete "$remote"
    fi
    if [ "$remote" = "nfront-shared" ] && rclone_remote_exists "$remote"; then
      # Pick the shared drive by name.
      drives=$(rclone backend drives "$remote:")
      mapfile -t drive_names < <(jq -r '.[].name' <<<"$drives")
      echo "Shared drive to mount as '$remote':"
      select drive_name in "${drive_names[@]}"; do
        [ -n "$drive_name" ] || continue
        rclone config update "$remote" team_drive="$(jq -r --arg name "$drive_name" '.[] | select(.name == $name) | .id' <<<"$drives")" config_refresh_token=false >/dev/null
        break
      done
    fi
    # Signed in, but no shared drive chosen: the remote would show My Drive instead.
    if [ "$remote" = "nfront-shared" ] && rclone_remote_exists "$remote" &&
      [ -z "$(rclone config dump | jq -r --arg remote "$remote" '.[$remote].team_drive // empty')" ]; then
      rclone config delete "$remote"
      echo "No shared drive was chosen."
    fi
  fi
  if rclone_remote_exists "$remote"; then
    echo "[done] Google Drive ($remote)"
    if systemd_running; then
      systemctl --user start "rclone-mount@$remote.service" || REMAINING+=("Google Drive ($remote) mount: systemctl --user status rclone-mount@$remote")
    fi
  else
    echo "[open] Google Drive ($remote)"
    REMAINING+=("Google Drive ($remote): re-run $0")
  fi
done

# ==========================================================
# 5. Private repositories. Existing checkouts are never touched.
# ==========================================================
if github_ssh_works; then
  for repo in nfront/nfront magnusriga/notes magnusriga/video-scraper; do
    [ -d "$HOME/${repo#*/}" ] || git clone "git@github.com:$repo.git" "$HOME/${repo#*/}" ||
      REMAINING+=("Repository $repo: git clone git@github.com:$repo.git ~/${repo#*/}")
  done
fi

# ==========================================================
# 6. Work repository `~/nfront`: its own first-time setup.
# ==========================================================
if [ -d "$HOME/nfront" ]; then
  # Doppler, so nothing is left to remember:
  # - Repository root: project `ci-cd`, config `org` (infrastructure scripts).
  # - Every app folder named like a Doppler project gets that project, with the
  #   personal config `dev_<user>` when it exists, else `dev`.
  # The scope is compared by value: an unset folder inherits its parent's scope,
  # so "is anything set" would be wrong.
  if doppler me &>/dev/null; then
    if [ "$(doppler configure get project --plain --scope "$HOME/nfront" 2>/dev/null)" != "ci-cd" ]; then
      (cd "$HOME/nfront" && doppler setup --project ci-cd --config org --no-interactive) ||
        REMAINING+=("Doppler in ~/nfront: cd ~/nfront && doppler setup --project ci-cd --config org")
    fi
    for dir in "$HOME"/nfront/apps/*/; do
      dir="${dir%/}"
      project=$(basename "$dir")
      doppler projects get "$project" &>/dev/null || continue
      [ "$(doppler configure get project --plain --scope "$dir" 2>/dev/null)" != "$project" ] || continue
      config="dev"
      ! doppler configs get "dev_$(id -un)" --project "$project" &>/dev/null || config="dev_$(id -un)"
      (cd "$dir" && doppler setup --project "$project" --config "$config" --no-interactive) ||
        REMAINING+=("Doppler in $dir: cd $dir && doppler setup --project $project --config $config")
    done
  else
    REMAINING+=("Doppler in ~/nfront and its app folders: sign in to Doppler, then re-run $0 (it runs \`doppler setup\` for you)")
  fi

  # Dependencies and git hooks.
  [ -d "$HOME/nfront/node_modules" ] || (cd "$HOME/nfront" && bun install) || REMAINING+=("nfront dependencies: cd ~/nfront && bun install")

  # Local Redis containers (`nfront-redis-*`, `nfront-redisinsight`), created by the repository's own script.
  if docker info &>/dev/null; then
    (cd "$HOME/nfront" && bun redis) || REMAINING+=("nfront Redis containers: cd ~/nfront && bun redis")
  fi

  # Claude Code plugins the repository enables: enabling does not download them.
  if command -v claude >/dev/null && [ -f "$HOME/nfront/.claude/settings.json" ]; then
    plugin_list=$(cd "$HOME/nfront" && claude plugin list --json)
    installed_plugins=$(jq -r '.[] | select(.scope == "project") | .id' <<<"$plugin_list")
    while IFS= read -r plugin; do
      if [ -n "$plugin" ] && ! grep -qxF "$plugin" <<<"$installed_plugins"; then
        (cd "$HOME/nfront" && claude plugin install "$plugin" --scope project) || REMAINING+=("Claude Code plugin $plugin: claude plugin install $plugin --scope project (in ~/nfront)")
      fi
    done < <(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$HOME/nfront/.claude/settings.json")
  fi
else
  REMAINING+=("Work repository ~/nfront: needs the GitHub SSH key")
fi

# ==========================================================
# Summary.
# ==========================================================
cat <<'EOF'

==> By hand, once:
  - Bluetooth: pair headphones, keyboard and AirPods again (pairings belong to the old adapter).
  - Chrome: sign in to restore bookmarks, passwords and extensions. Sign in again in the
    agents' Chrome (`nfront-codex-chrome.service`), its profile is not carried over.
  - nFront CRM Chrome extension: `cd ~/nfront/apps/crm-extension && doppler run -- bun run build:local`,
    then chrome://extensions > Developer mode > Load unpacked > `.output/chrome-mv3`.
  - Neovim: `:Copilot auth`.
  - Claude Code and Codex: authorise MCP connectors again on first use (`/mcp`, `codex mcp login <name>`).
  - Only when needed: `stripe login`, `neonctl auth`, `hcp auth login`, `infracost auth login`, `argocd login <server> --sso`.
  - Private data that is not in this repository (agent memory, kubeconfigs): restore from its private home.
EOF

if [ "${#OPTIONAL_REMAINING[@]}" -gt 0 ]; then
  log "Not signed in, only needed for some work:"
  printf '  - %s\n' "${OPTIONAL_REMAINING[@]}"
fi

mkdir -p "$(dirname "$DONE_MARKER")"
if [ "${#REMAINING[@]}" -eq 0 ]; then
  touch "$DONE_MARKER"
  log "All sign-ins are done."
  exit 0
fi

log "Still open:"
printf '  - %s\n' "${REMAINING[@]}"
echo "Continue any time with: $0"
if [ "$INTERACTIVE" = true ]; then
  answer=""
  read -r -p "Open this again at the next login? [Y/n] " answer
  case "$answer" in
  n | N) touch "$DONE_MARKER" ;;
  *) rm -f "$DONE_MARKER" ;;
  esac
fi
