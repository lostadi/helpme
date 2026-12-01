#!/usr/bin/env bash
# helpme install.sh — bootstrap helpme on any machine
#
# Required dependency: OSTADIX
#   https://github.com/lostadi/OSTADIX
#   checkout at ./OSTADIX if present, otherwise ~/OSTADIX (see deps.toml)
#
# Usage:
#   git clone https://github.com/lostadi/helpme.git ~/helpme
#   cd ~/helpme && ./install.sh
#
# Environment overrides:
#   O_LANG_ROOT  — OSTADIX checkout (OLANG_DIR also accepted)
#   OLANG        — OSTADIX runtime executable (default: O on PATH)
#   O_BACKENDS_DIR — optional absolute OSTADIX backend directory
#   HELPME_DIR   — where helpme data lives       (default: ~/.local/share/helpme)
#   HELPME_BIN   — where to install the wrapper  (default: ~/.local/bin)

set -euo pipefail

HELPME_DIR="${HELPME_DIR:-${HOME}/.local/share/helpme}"
HELPME_BIN="${HELPME_BIN:-${HOME}/.local/bin}"
OLANG_REPO="https://github.com/lostadi/OSTADIX.git"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Prefer an explicitly configured checkout, then a sibling or home checkout.
OSTADIX_DIR="${O_LANG_ROOT:-${OLANG_DIR:-}}"
if [[ -z "$OSTADIX_DIR" ]]; then
    if [[ -f "${REPO_DIR}/OSTADIX/Cargo.toml" ]]; then
        OSTADIX_DIR="${REPO_DIR}/OSTADIX"
    else
        OSTADIX_DIR="${HOME}/OSTADIX"
    fi
fi

log()  { printf '\033[1;32m[helpme]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[helpme]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[helpme]\033[0m %s\n' "$*" >&2; exit 1; }

# --- Step 1: locate or install OSTADIX --- #
if [[ -n "${OLANG:-}" ]]; then
    command -v "$OLANG" >/dev/null 2>&1 || die "OSTADIX runtime not found: $OLANG"
elif [[ -n "${O_LANG_ROOT:-}${OLANG_DIR:-}" && -x "${OSTADIX_DIR}/target/release/O" ]]; then
    OLANG="${OSTADIX_DIR}/target/release/O"
elif command -v O >/dev/null 2>&1; then
    OLANG="O"
else
    if [[ ! -e "$OSTADIX_DIR" ]]; then
        log "Cloning OSTADIX into $OSTADIX_DIR..."
        git clone "$OLANG_REPO" "$OSTADIX_DIR"
    fi
    OSTADIX_DIR="$(cd -- "$OSTADIX_DIR" && pwd -P)"
    OLANG="${OSTADIX_DIR}/target/release/O"
    if [[ ! -x "$OLANG" ]]; then
        [[ -x "${OSTADIX_DIR}/install" ]] || die "OSTADIX installer not found in $OSTADIX_DIR"
        log "Installing the OSTADIX runtime..."
        "${OSTADIX_DIR}/install" runtime
    fi
    [[ -x "$OLANG" ]] || die "OSTADIX runtime not found: $OLANG"
fi
if [[ -z "${O_BACKENDS_DIR:-${BACKENDS_DIR:-}}" && -d "${OSTADIX_DIR}/backends" ]]; then
    O_BACKENDS_DIR="$(cd -- "${OSTADIX_DIR}/backends" && pwd -P)"
    export O_BACKENDS_DIR
fi
"$OLANG" version --json >/dev/null || die "Install the current OSTADIX runtime or set OLANG."
log "Using OSTADIX runtime $OLANG"

# --- Step 2: validate and copy the helpme programs --- #
PROGS=(
    reindex.O
    lookup.O
    ai_explain.O
    search.O
    map.O
    doctor.O
    stats.O
    undoc.O
    topics.O
    system.O
    setup.O
)
for prog in "${PROGS[@]}"; do
    "$OLANG" --check "${REPO_DIR}/${prog}" >/dev/null || die "OSTADIX could not check ${prog}."
done
log "Setting up ${HELPME_DIR}..."
mkdir -p "${HELPME_DIR}/db" "${HELPME_BIN}"
for prog in "${PROGS[@]}"; do
    cp "${REPO_DIR}/${prog}" "${HELPME_DIR}/${prog}"
    chmod +x "${HELPME_DIR}/${prog}"
    log "Installed ${prog}"
done

# --- Step 3: install wrapper --- #
cp "${REPO_DIR}/helpme" "${HELPME_BIN}/helpme"
chmod +x "${HELPME_BIN}/helpme"
log "Wrapper installed: ${HELPME_BIN}/helpme"

if ! echo "$PATH" | tr ':' '\n' | grep -qx "$HELPME_BIN"; then
    warn "$HELPME_BIN not in \$PATH."
    warn "Add to your shell rc:  export PATH=\"\${HOME}/.local/bin:\${PATH}\""
fi

# --- Step 4: optional dependencies and initial reindex --- #
export HELPME_DB="${HELPME_DIR}/db/index.db"
export OLANG HELPME_DIR

log "Installing/upgrading optional deps for this system (man, tldr, bat, …)..."
if "${HELPME_BIN}/helpme" setup; then
    log "Optionals setup finished."
else
    warn "Optionals setup had errors — run: helpme setup"
fi

log "Running initial reindex (takes a few minutes)..."
"${HELPME_BIN}/helpme" reindex

log ""
log "✓ Done. helpme makes hidden CLI knowledge visible."
log "  Try:"
log "    helpme setup        — install/upgrade optional deps for this OS"
log "    helpme system       — machine, package managers, essential commands"
log "    helpme              — fuzzy-browse every indexed command"
log "    helpme map          — PATH / Termux / coverage map"
log "    helpme doctor       — what's missing on this machine"
log "    helpme search zip   — find tools by what they do"
log "    helpme topics       — Termux/shell knowledge that isn't a binary"
log "    helpme git          — man / --help / tldr for one command"
log "    helpme ai git       — plain-language summary (local LLM)"
