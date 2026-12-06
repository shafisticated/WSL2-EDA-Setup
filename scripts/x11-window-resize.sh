#!/usr/bin/env bash
# x11-window-resize.sh — resize an X window directly, bypassing WSLg's outer frame.
#
# Why: on this host WSLg corrupts the app window when the *Windows* frame is dragged
# (vertical-stripe garbage). Resizing the X window itself makes the app re-lay out
# correctly. Verified 2026-12-06 with Synopsys Fusion Compiler (see
# docs/eda/synopsys-fusion-compiler-vX-2025.06-SP3.md §5.6).
#
# Usage:  bash scripts/x11-window-resize.sh <WIDTH> <HEIGHT> [window-name-substring]
#         DISPLAY=:0 bash scripts/x11-window-resize.sh 1600 900 "Fusion Compiler"
set -u

W=${1:?usage: $0 WIDTH HEIGHT [name-substring]}
H=${2:?usage: $0 WIDTH HEIGHT [name-substring]}
NAME=${3:-Fusion Compiler}
BIN=/tmp/x11-window-resize

if [ ! -x "$BIN" ] || [ /tmp/x11-window-resize.c -nt "$BIN" ]; then
  cat > /tmp/x11-window-resize.c <<'C'
#include <X11/Xlib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static Display *d;
static Window find(Window w, const char *n) {
  char *s = NULL; Window r = 0;
  if (XFetchName(d, w, &s) && s) { if (strstr(s, n)) r = w; XFree(s); }
  if (r) return r;
  Window rr, p, *k; unsigned int c;
  if (XQueryTree(d, w, &rr, &p, &k, &c)) {
    for (unsigned int i = 0; i < c && !r; i++) r = find(k[i], n);
    if (k) XFree(k);
  }
  return r;
}
int main(int argc, char **argv) {
  if (argc < 3) { fprintf(stderr, "usage: %s W H [name]\n", argv[0]); return 2; }
  d = XOpenDisplay(NULL);
  if (!d) { fprintf(stderr, "cannot open display\n"); return 1; }
  Window w = find(DefaultRootWindow(d), argc > 3 ? argv[3] : "Fusion Compiler");
  if (!w) { fprintf(stderr, "window not found\n"); return 1; }
  XResizeWindow(d, w, (unsigned)atoi(argv[1]), (unsigned)atoi(argv[2]));
  XSync(d, False);
  printf("resized 0x%lx to %sx%s\n", (unsigned long)w, argv[1], argv[2]);
  XCloseDisplay(d);
  return 0;
}
C
  gcc /tmp/x11-window-resize.c -o "$BIN" -lX11 || { echo "build failed (need gcc + libX11-devel)" >&2; exit 1; }
fi

"$BIN" "$W" "$H" "$NAME"
