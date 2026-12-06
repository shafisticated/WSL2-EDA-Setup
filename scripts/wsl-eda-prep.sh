#!/usr/bin/env bash
# Installs RHEL 8 runtime dependencies for Synopsys Custom Compiler / EDA tools.
# Run as root:  wsl -d RHEL8 -u root -- bash scripts/wsl-eda-prep.sh
set -u
PKGS=(
  motif libXp libXmu libXt libXpm libXext libXi libXrender libXfixes
  libXcursor libXrandr libXcomposite libXdamage libXtst libSM libICE libXft
  fontconfig freetype mesa-libGL mesa-libGLU libnsl libnsl2
  ksh tcsh iproute xterm xorg-x11-xauth
  xorg-x11-fonts-misc xorg-x11-fonts-75dpi xorg-x11-fonts-100dpi
  xorg-x11-fonts-ISO8859-1-75dpi
  dejavu-sans-fonts dejavu-serif-fonts dejavu-sans-mono-fonts
  redhat-lsb-core unzip which file tar gzip bzip2 glibc-langpack-en
  compat-libstdc++-33 bc
)
ok=(); miss=()
for p in "${PKGS[@]}"; do
  if rpm -q "$p" >/dev/null 2>&1 || dnf -q list --available "$p" >/dev/null 2>&1; then
    ok+=("$p")
  else
    miss+=("$p")
  fi
done
echo "== not in repos: ${miss[*]:-none}"
echo "== installing ${#ok[@]} packages"
dnf -y install "${ok[@]}" 2>&1 | tail -25

install -d -o eda -g eda /opt/synopsys /tools
chown eda:eda /opt/synopsys
echo "== install dirs ready: /opt/synopsys /tools"

# --- open file descriptors (Synopsys recommends >= 65535) ---
cat > /etc/security/limits.d/99-eda.conf <<'EOF'
eda  soft  nofile  65536
eda  hard  nofile  1048576
*    soft  nofile  65536
*    hard  nofile  1048576
EOF
install -d /etc/systemd/system.conf.d
cat > /etc/systemd/system.conf.d/99-eda-limits.conf <<'EOF'
[Manager]
DefaultLimitNOFILE=65536:1048576
EOF
# WSL starts shells without PAM, so limits.conf alone does not apply
cat > /etc/profile.d/99-eda-ulimit.sh <<'EOF'
ulimit -Sn 65536 2>/dev/null || true
EOF
chmod 644 /etc/profile.d/99-eda-ulimit.sh
systemctl daemon-reexec >/dev/null 2>&1 || true
echo "== nofile soft limit: $(bash -lc 'ulimit -Sn')"
