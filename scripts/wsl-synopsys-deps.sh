#!/usr/bin/env bash
# Installs runtime dependencies for Synopsys Fusion Compiler vX-2025.06-SP3 (RHEL 8 / WSL2).
# Run as root:  wsl -d RHEL8 -u root -- bash scripts/wsl-synopsys-deps.sh
set -u

PKGS=(
  motif libXp libXmu libXt libXpm libXext libXi libXrender libXfixes
  libXcursor libXrandr libXcomposite libXdamage libXtst libSM libICE libXft
  fontconfig freetype mesa-libGL mesa-libGLU libnsl libnsl2
  ksh tcsh iproute xterm xorg-x11-xauth
  xorg-x11-fonts-misc xorg-x11-fonts-75dpi xorg-x11-fonts-100dpi
  xorg-x11-fonts-ISO8859-1-75dpi
  dejavu-sans-fonts dejavu-serif-fonts dejavu-sans-mono-fonts
  redhat-lsb-core unzip which file tar gzip bzip2 glibc-langpack-en bc
  alsa-lib graphite2   # libasound.so.2, libgraphite2.so.3 (smoke-test findings)
  # found by the Fusion Compiler smoke test (lm_shell_exec / dgcom_exec / icc2_lm_exec)
  alsa-lib    # libasound.so.2
  graphite2   # libgraphite2.so.3
)

# Use the system's RHEL repos when available. If the subscription is missing or the
# consumer identity was deleted, fall back to the RHEL-8-compatible Rocky 8.10 mirrors
# for this run only (no repo files are written).
REPO_OPTS=()
if ! dnf -q repolist 2>/dev/null \
     | grep -vE '^(Updating|Unable|This system|No repositories|repo id)' | grep -q .; then
  echo "== no RHEL repos available; using Rocky 8.10 mirrors for this run"
  BASE=https://dl.rockylinux.org/pub/rocky/8.10
  REPO_OPTS=(
    --disablerepo='*'
    --repofrompath=rocky-baseos,$BASE/BaseOS/x86_64/os/
    --repofrompath=rocky-appstream,$BASE/AppStream/x86_64/os/
    --setopt=rocky-baseos.gpgcheck=0 --setopt=rocky-appstream.gpgcheck=0
  )
fi

ok=(); miss=()
for p in "${PKGS[@]}"; do
  if rpm -q "$p" >/dev/null 2>&1 || dnf -q "${REPO_OPTS[@]}" list --available "$p" >/dev/null 2>&1; then
    ok+=("$p")
  else
    miss+=("$p")
  fi
done
echo "== not in repos: ${miss[*]:-none}"
echo "== installing ${#ok[@]} packages"
dnf -y "${REPO_OPTS[@]}" install "${ok[@]}" 2>&1 | tail -25

# mmap headroom for mmap-heavy EDA work (Fusion Compiler / Virtuoso)
SYSCTL_CONF=/etc/sysctl.d/99-eda.conf
if [ ! -f "$SYSCTL_CONF" ]; then
  echo 'vm.max_map_count = 262144' | tee "$SYSCTL_CONF" >/dev/null
  sysctl --system >/dev/null 2>&1 || true
fi

echo "== runtime dependencies installed; see docs/eda/synopsys-fusion-compiler-vX-2025.06-SP3.md"
