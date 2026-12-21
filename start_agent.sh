#!/usr/bin/env bash
# Start a shell inside one of the CliCodingAgents containers.
#
#   start_agent.sh                  list the available agents
#   start_agent.sh <agent> [opts]   start a shell in that agent's container
#
# The current folder is mounted at the same path inside the container, with a
# per-folder home in ./.apptainer-home. If the agent's image is not found
# locally, it is pulled from GitHub Container Registry.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
registry="${CLI_AGENTS_REGISTRY:-oras://ghcr.io/robot144}"

# ---------------------------------------------------------------------------
# Agent table. To add an agent, add a line here and a case in agent_messages.
#   name | command in container | description | workspace instructions
# An image with several agents lists its commands separated by slashes.
# workspace instructions: none, agents (copy /opt/AGENTS.md if missing),
#                         claude (as agents, plus a CLAUDE.md symlink)
# ---------------------------------------------------------------------------
agent_table=(
  "antigravity|agy|Google Antigravity CLI|none"
  "claude|claude|Anthropic Claude Code|claude"
  "codex|codex|OpenAI Codex CLI|none"
  "copilot|copilot|GitHub Copilot CLI|none"
  "lumo|lumo|Proton Lumo Code|agents"
  "mistral|vibe|Mistral Vibe CLI|none"
  "multi|claude/copilot/agy/lumo/vibe|All agents except Codex|claude"
)

agent_messages() {
  case "$1" in
    antigravity)
      echo "Antigravity will prompt for workspace trust on first launch."
      echo "Authentication uses the local keyring when available and otherwise falls back to browser or SSH-style login."
      ;;
    claude)
      echo "You will be prompted to authenticate on first use."
      ;;
    codex)
      echo "The first time you run it, authenticate with your ChatGPT account or an API key."
      ;;
    copilot)
      echo "Copilot commands start with a /, for example: /help"
      echo "Use '/login' to authenticate with GitHub Copilot if needed,"
      echo "and /model to switch between available models."
      ;;
    lumo)
      echo "Run 'lumo login' to sign in with your Proton account on first use."
      ;;
    mistral)
      if [[ -z "${MISTRAL_API_KEY:-}" ]]; then
        echo "Warning: MISTRAL_API_KEY is not set. Set it before running mistral-vibe." >&2
      fi
      ;;
    multi)
      echo "Log in to each agent once before letting one agent start another."
      echo "The agents share one home folder, so each can read the others' credentials."
      if [[ -z "${MISTRAL_API_KEY:-}" ]]; then
        echo "Warning: MISTRAL_API_KEY is not set. Set it if you want to use vibe." >&2
      fi
      ;;
  esac
}

# Extra arguments for apptainer exec, per agent.
agent_env_args() {
  case "$1" in
    mistral|multi) printf '%s\0' --env "MISTRAL_API_KEY=${MISTRAL_API_KEY:-}" ;;
  esac
}

# ---------------------------------------------------------------------------
# Image lookup
# ---------------------------------------------------------------------------
# Two image locations:
#   default:  <script dir>/<agent>-cli.sif              downloaded once, then reused
#   --local:  <script dir>/<agent>-cli/<agent>-cli.sif  your own build, e.g. to test
#                                                       before uploading
downloaded_image()  { printf '%s' "$script_dir/$1-cli.sif"; }
local_build_image() { printf '%s' "$script_dir/$1-cli/$1-cli.sif"; }

# Per-agent override of the image reference, e.g. CLAUDE_IMAGE_REF.
image_ref_for() {
  local name="$1" var
  var="$(tr '[:lower:]' '[:upper:]' <<<"$name")_IMAGE_REF"
  printf '%s' "${!var:-$registry/$name-cli:latest}"
}

list_agents() {
  local entry name cmd desc instr downloaded local_build
  echo "Available agents:"
  echo
  printf '  %-12s %-29s %-24s %-12s %s\n' "AGENT" "COMMAND" "DESCRIPTION" "DOWNLOADED" "LOCAL BUILD (--local)"
  for entry in "${agent_table[@]}"; do
    IFS='|' read -r name cmd desc instr <<<"$entry"
    downloaded="no" local_build="no"
    [[ -f "$(downloaded_image "$name")" ]] && downloaded="yes"
    [[ -f "$(local_build_image "$name")" ]] && local_build="yes"
    printf '  %-12s %-29s %-24s %-12s %s\n' "$name" "$cmd" "$desc" "$downloaded" "$local_build"
  done
  echo
  echo "Images are downloaded to $script_dir/<agent>-cli.sif on first start."
  echo "Usage: $(basename "$0") <agent> [--bind ...] [--bind-ro ...] [--bind-file FILE] [--bind-file-ro FILE] [--local] [--dry-run]"
  echo "Run '$(basename "$0") --help' for details."
}

usage() {
  cat <<EOF
Usage: $(basename "$0") <agent> [--bind PATH|HOST:CONTAINER] [--bind-ro PATH|HOST:CONTAINER] \\
                      [--bind-file FILE] [--bind-file-ro FILE] [--local] [--dry-run]
       $(basename "$0")            list the available agents

Starts a shell in the agent's container, with the current folder mounted at the
same path inside the container.

Bind options:
  --bind         Add a read-write bind mount.
  --bind-ro      Add a read-only bind mount.
  --bind-file    Read additional read-write bind specs from a file.
  --bind-file-ro Read additional read-only bind specs from a file.

Other options:
  --local        Use your own build in <script dir>/<agent>-cli/<agent>-cli.sif
                 instead of the downloaded image, e.g. to test before uploading.
  --dry-run      Print the apptainer command instead of running it.

When only one host path is given, it is mounted at the same resolved path inside
the container.
If present, binds.txt and binds-ro.txt in the current working directory are
loaded automatically.

By default the image is <script dir>/<agent>-cli.sif. If it is missing, it is
downloaded once from $registry/<agent>-cli:latest
(override per agent with e.g. CLAUDE_IMAGE_REF) and reused after that.
To get a newer image, delete the .sif file; it is downloaded again on next start.
EOF
}

# ---------------------------------------------------------------------------
# Select the agent
# ---------------------------------------------------------------------------
if [[ $# -eq 0 ]]; then
  list_agents
  exit 0
fi

case "$1" in
  -h|--help) usage; exit 0 ;;
  -l|--list) list_agents; exit 0 ;;
esac

agent="$1"
shift
agent_cmd="" agent_desc="" agent_instr=""
for entry in "${agent_table[@]}"; do
  IFS='|' read -r name cmd desc instr <<<"$entry"
  if [[ "$name" == "$agent" ]]; then
    agent_cmd="$cmd" agent_desc="$desc" agent_instr="$instr"
    break
  fi
done
if [[ -z "$agent_cmd" ]]; then
  echo "Unknown agent: $agent" >&2
  echo >&2
  list_agents >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# Bind handling (shared with the per-agent launchers)
# ---------------------------------------------------------------------------
bind_path="$(pwd -P)"
# Use a per-working-directory home so each session is isolated
home_dir_host="$bind_path/.apptainer-home"
home_dir_container="$home_dir_host"
bootstrap_sentinel_host="$home_dir_host/bootstrap-finished"
additional_bind_args=()
default_bind_file="$bind_path/binds.txt"
default_bind_file_ro="$bind_path/binds-ro.txt"
rw_bind_specs=()
ro_bind_specs=()
declare -A seen_rw_bind_specs=()
declare -A seen_ro_bind_specs=()
dry_run=0
use_local=0

normalize_bind_spec() {
  local raw_spec="$1"
  local base_dir="$2"
  local host_part
  local container_part

  if [[ "$raw_spec" == *:* ]]; then
    host_part="${raw_spec%%:*}"
    container_part="${raw_spec#*:}"
  else
    host_part="$raw_spec"
    container_part="$raw_spec"
  fi

  if [[ -z "$host_part" || -z "$container_part" ]]; then
    echo "Invalid bind spec: $raw_spec" >&2
    exit 1
  fi

  if [[ "$host_part" != /* ]]; then
    host_part="${base_dir}/${host_part}"
    # A single relative path is mounted at the same resolved path inside.
    if [[ "$raw_spec" != *:* ]]; then
      container_part="$host_part"
    fi
  fi

  if [[ "$container_part" != /* ]]; then
    echo "Bind container path must be absolute: $container_part" >&2
    exit 1
  fi

  if [[ ! -e "$host_part" ]]; then
    echo "Bind host path does not exist: $host_part" >&2
    exit 1
  fi

  printf '%s:%s' "$host_part" "$container_part"
}

add_bind_arg() {
  local option_name="$1"
  local raw_spec="$2"
  local base_dir="$3"
  local normalized_spec

  normalized_spec="$(normalize_bind_spec "$raw_spec" "$base_dir")"
  case "$option_name" in
    --bind)
      if [[ -n "${seen_rw_bind_specs[$normalized_spec]:-}" ]]; then
        return
      fi
      seen_rw_bind_specs["$normalized_spec"]=1
      additional_bind_args+=("--bind" "$normalized_spec")
      rw_bind_specs+=("$normalized_spec")
      ;;
    --bind-ro)
      if [[ -n "${seen_ro_bind_specs[$normalized_spec]:-}" ]]; then
        return
      fi
      seen_ro_bind_specs["$normalized_spec"]=1
      additional_bind_args+=("--bind" "${normalized_spec}:ro")
      ro_bind_specs+=("$normalized_spec")
      ;;
    *)
      echo "Unsupported bind option: $option_name" >&2
      exit 1
      ;;
  esac
}

persist_bind_specs() {
  local bind_file="$1"
  shift
  local spec

  if [[ $# -eq 0 ]]; then
    return
  fi

  touch "$bind_file"
  for spec in "$@"; do
    if ! grep -Fqx "$spec" "$bind_file"; then
      printf '%s\n' "$spec" >> "$bind_file"
    fi
  done
}

load_bind_file() {
  local option_name="$1"
  local bind_file="$2"
  local bind_file_dir
  local line
  local trimmed

  if [[ ! -f "$bind_file" ]]; then
    echo "Bind file not found: $bind_file" >&2
    exit 1
  fi

  bind_file_dir="$(cd "$(dirname "$bind_file")" && pwd -P)"

  while IFS= read -r line || [[ -n "$line" ]]; do
    trimmed="${line#"${line%%[![:space:]]*}"}"
    trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"

    if [[ -z "$trimmed" || "$trimmed" == \#* ]]; then
      continue
    fi

    if [[ "$trimmed" == *:* ]]; then
      local host_part="${trimmed%%:*}"
      local container_part="${trimmed#*:}"
      if [[ "$host_part" != /* ]]; then
        host_part="${bind_file_dir}/${host_part}"
      fi
      add_bind_arg "$option_name" "${host_part}:${container_part}" "$bind_file_dir"
    else
      add_bind_arg "$option_name" "$trimmed" "$bind_file_dir"
    fi
  done < "$bind_file"
}

if [[ -f "$default_bind_file" ]]; then
  load_bind_file "--bind" "$default_bind_file"
fi

if [[ -f "$default_bind_file_ro" ]]; then
  load_bind_file "--bind-ro" "$default_bind_file_ro"
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --bind|--bind-ro|--bind-file|--bind-file-ro)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for $1" >&2
        usage >&2
        exit 1
      fi
      case "$1" in
        --bind|--bind-ro)
          add_bind_arg "$1" "$2" "$bind_path"
          ;;
        --bind-file)
          load_bind_file "--bind" "$2"
          ;;
        --bind-file-ro)
          load_bind_file "--bind-ro" "$2"
          ;;
      esac
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    --local)
      use_local=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ $dry_run -eq 0 ]] && ! command -v apptainer >/dev/null 2>&1; then
  echo "apptainer is not installed or not on PATH" >&2
  exit 1
fi

if [[ ! -d "$bind_path" ]]; then
  echo "Bind path is not a directory: $bind_path" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# Image: use a local one, or pull it
# ---------------------------------------------------------------------------
if [[ $use_local -eq 1 ]]; then
  image="$(local_build_image "$agent")"
  if [[ ! -f "$image" ]]; then
    echo "No local build found: $image" >&2
    echo "Build it first with $script_dir/$agent-cli/build_$agent.sh, or start without --local." >&2
    exit 1
  fi
  echo "Using local build (--local): $image"
else
  image="$(downloaded_image "$agent")"
  if [[ ! -f "$image" ]]; then
    image_ref="$(image_ref_for "$agent")"
    echo "Image not downloaded yet for '$agent'."
    echo "Pulling image from: $image_ref"
    echo "                to: $image"
    if [[ $dry_run -eq 0 ]]; then
      apptainer pull "$image" "$image_ref"
    fi
  fi
fi

if [[ $dry_run -eq 0 ]]; then
  persist_bind_specs "$default_bind_file" "${rw_bind_specs[@]}"
  persist_bind_specs "$default_bind_file_ro" "${ro_bind_specs[@]}"
  mkdir -p "$home_dir_host"
fi

# GNOME settings (used by the epiphany browser) are stored in a keyfile in the
# container home, instead of being written over the shared session bus to the
# host's dconf database. Pre-set the keyfile so epiphany does not ask to become
# the default browser.
# Inside the container, ~ is the project home above, not your host home. Mounted
# folders keep their host path, so ~/host (a link to the host home path) and
# $HOST_HOME reach them, e.g. ~/host/Nextcloud/data. Folders that are not mounted
# do not appear there. On the host itself the link shows your real home.
host_home="${HOME:-}"
host_link="$home_dir_host/host"
if [[ $dry_run -eq 0 && -n "$host_home" && "$host_home" != "$home_dir_host" ]]; then
  if [[ ! -e "$host_link" && ! -L "$host_link" ]]; then
    ln -s "$host_home" "$host_link"
  elif [[ ! -L "$host_link" ]]; then
    echo "Warning: $host_link exists and is not a link; ~/host is not available." >&2
  fi
fi

# A note in the container home and in the host home path inside the container,
# saying that neither is your real home. The host home path is read-only in the
# container, so the note is mounted there as a file.
marker_name="THIS_IS_NOT_THE_REAL_HOME_OF_THE_HOST"
marker_file="$home_dir_host/$marker_name"
if [[ $dry_run -eq 0 && ! -d "$marker_file" ]]; then
  cat > "$marker_file" <<EOF
This is not your real home folder on the host.
Inside the container, ~ is the project's .apptainer-home:
  $home_dir_host
Only mounted folders appear under ${host_home:-your host home}; the rest of your home is not here.
Reach mounted folders with full paths, ~/host/... or \$HOST_HOME/...
EOF
fi
# Mount it into the host home path only if that path is not itself mounted
# (e.g. when started from your home folder): there the note would be wrong, and
# Apptainer could create an empty file in your real home.
marker_args=()
host_home_is_mounted() {
  local spec dest
  for dest in "$bind_path" "${rw_bind_specs[@]#*:}" "${ro_bind_specs[@]#*:}"; do
    [[ "$host_home" == "$dest" || "$host_home" == "$dest"/* ]] && return 0
  done
  return 1
}
if [[ -n "$host_home" && "$host_home" != "$home_dir_host" ]] && ! host_home_is_mounted; then
  marker_args+=(--bind "$marker_file:$host_home/$marker_name:ro")
fi

gsettings_keyfile="$home_dir_host/.config/glib-2.0/settings/keyfile"
if [[ $dry_run -eq 0 && ! -e "$gsettings_keyfile" ]]; then
  mkdir -p "$(dirname "$gsettings_keyfile")"
  printf '[org/gnome/epiphany]\nask-for-default=false\n' > "$gsettings_keyfile"
fi

# ---------------------------------------------------------------------------
# Host passthrough: GPU, X11, D-Bus
# ---------------------------------------------------------------------------
# NVIDIA GPU passthrough: add --nv if driver is available
gpu_args=()
if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
  echo "NVIDIA GPU detected — enabling GPU passthrough (--nv)."
  gpu_args+=(--nv)
fi

# X11 forwarding: bind Xauthority into container if available
x11_args=()
if [[ -n "${DISPLAY:-}" ]]; then
  x11_args+=(--env "DISPLAY=$DISPLAY")
  if [[ -n "${XAUTHORITY:-}" && -f "$XAUTHORITY" ]]; then
    x11_args+=(--bind "$XAUTHORITY:/root/.Xauthority" --env "XAUTHORITY=/root/.Xauthority")
  fi
fi

# D-Bus session bus and XDG_RUNTIME_DIR: used for keyring, URL-open and browser flows
dbus_args=()
if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
  dbus_args+=(--env "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS")
  if [[ "$DBUS_SESSION_BUS_ADDRESS" == unix:path=* ]]; then
    dbus_socket_path="${DBUS_SESSION_BUS_ADDRESS#unix:path=}"
    if [[ -S "$dbus_socket_path" ]]; then
      dbus_args+=(--bind "$dbus_socket_path:$dbus_socket_path")
    fi
  fi
fi

if [[ -n "${XDG_RUNTIME_DIR:-}" && -d "${XDG_RUNTIME_DIR}" ]]; then
  dbus_args+=(--env "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" --bind "$XDG_RUNTIME_DIR:$XDG_RUNTIME_DIR")
fi

agent_args=()
while IFS= read -r -d '' arg; do
  agent_args+=("$arg")
done < <(agent_env_args "$agent")

# ---------------------------------------------------------------------------
# Command run inside the container
# ---------------------------------------------------------------------------
inner_cmd="if [[ ! -f \"$bootstrap_sentinel_host\" ]]; then /opt/bootstrap-workspace.sh; fi;"
case "$agent_instr" in
  agents|claude)
    inner_cmd+=" if [[ ! -f \"AGENTS.md\" && -f \"/opt/AGENTS.md\" ]]; then cp /opt/AGENTS.md AGENTS.md; fi;"
    ;;
esac
if [[ "$agent_instr" == claude ]]; then
  # Claude Code reads CLAUDE.md rather than AGENTS.md.
  inner_cmd+=" if [[ ! -e \"CLAUDE.md\" && -f \"AGENTS.md\" ]]; then ln -s AGENTS.md CLAUDE.md; fi;"
fi
# Welcome message inside the container, just before the shell starts, so it is
# not scrolled away by the bootstrap output. robot-say (from opt/robot-say) is only
# in images built with it; older images fall back to plain echo.
welcome_text="$agent_desc"$'\n'"Type '${agent_cmd//\//\' or \'}' to start."
welcome_quoted="$(printf '%q' "$welcome_text")"
# Check inside the container that each extra folder is really mounted, so a
# failed mount shows up at start instead of as a missing folder later.
mount_check() {
  local kind="$1" spec dest
  shift
  for spec in "$@"; do
    dest="${spec#*:}"
    printf ' if [[ -d %q ]]; then echo "Mounted (%s): "%q" ($(ls -A %q | wc -l) entries)"; else echo "WARNING: not mounted (%s): "%q >&2; fi;' \
      "$dest" "$kind" "$dest" "$dest" "$kind" "$dest"
  done
}
inner_cmd+="$(mount_check read-write "${rw_bind_specs[@]}")$(mount_check read-only "${ro_bind_specs[@]}")"
inner_cmd+=" if command -v robot-say >/dev/null 2>&1; then robot-say $welcome_quoted; else echo $welcome_quoted; fi;"
inner_cmd+=" exec /bin/bash -i"

echo "Mounting current folder into container at the same path: $bind_path"
echo "Using host home: $home_dir_host"
echo "Container home target: $home_dir_container"
echo "Starting shell in container: $image"
echo "Use 'exit' to leave the container shell."
for spec in "${rw_bind_specs[@]}"; do echo "Extra folder (read-write): ${spec%%:*} -> ${spec#*:}"; done
for spec in "${ro_bind_specs[@]}"; do echo "Extra folder (read-only):  ${spec%%:*} -> ${spec#*:}"; done
agent_messages "$agent"
echo "Python environment manager 'pixi' is available (https://pixi.sh)."
if [[ -n "$host_home" ]]; then
  echo "Inside, ~ is the project home. Mounted host folders are under ~/host and \$HOST_HOME ($host_home)."
fi

apptainer_cmd=(apptainer exec --no-home
  # Do not let a host library path leak in (e.g. libzstd clash with Julia).
  --env LD_LIBRARY_PATH=/.singularity.d/libs
  # Store GNOME settings in the keyfile above, not in the host's dconf database.
  --env GSETTINGS_BACKEND=keyfile
  # The host home path, for reaching mounted folders: see ~/host above.
  ${host_home:+--env "HOST_HOME=$host_home"}
  "${agent_args[@]}"
  --home "$home_dir_container"
  --bind "$bind_path:$bind_path"
  --bind "$home_dir_host:$home_dir_container"
  "${additional_bind_args[@]}"
  "${marker_args[@]}"
  --pwd "$bind_path"
  "${gpu_args[@]}"
  "${x11_args[@]}"
  "${dbus_args[@]}"
  "$image"
  /bin/bash -lc "$inner_cmd")

if [[ $dry_run -eq 1 ]]; then
  echo
  echo "Dry run, would execute:"
  # Do not print secrets passed in through the environment.
  printf ' %q' "${apptainer_cmd[@]}" | sed -E 's/(MISTRAL_API_KEY=)[^ ]+/\1***/'
  echo
  exit 0
fi

exec "${apptainer_cmd[@]}"
