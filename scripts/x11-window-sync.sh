#!/usr/bin/env bash
# x11-window-sync.sh — keep an app's X window matched to its WSLg frame AND force repaint.
#
# Problem on this host: WSLg resizes its outer frame without resizing the X window inside it.
# The uncovered band is drawn from stale memory (vertical-stripe garbage) and the app never
# re-lays out because it never sees the size change.
#
# This watcher, on every frame size change:
#   1. resizes the app's X window to fill the frame (frame minus decoration), and
#   2. sends XClearArea(exposures=True) over the whole window so the app repaints.
#
# Usage: DISPLAY=:0 nohup bash scripts/x11-window-sync.sh ["Fusion Compiler"] [dx] [dy] &
set -u
NAME=${1:-Fusion Compiler}
DX=${2:-76}
DY=${3:-97}
BIN=/tmp/x11-window-sync

cat > /tmp/x11-window-sync.c <<'C'
#include <X11/Xlib.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <stdlib.h>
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
  const char *name = argc > 1 ? argv[1] : "Fusion Compiler";
  int dx = argc > 2 ? atoi(argv[2]) : 76;
  int dy = argc > 3 ? atoi(argv[3]) : 97;
  int lastW = -1, lastH = -1;
  d = XOpenDisplay(NULL);
  if (!d) { fprintf(stderr, "cannot open display\n"); return 1; }
  Window child = find(DefaultRootWindow(d), name);
  if (!child) { fprintf(stderr, "window not found\n"); return 1; }
  Window root, parent = 0, *kids; unsigned int nk;
  if (XQueryTree(d, child, &root, &parent, &kids, &nk)) { if (kids) XFree(kids); }
  if (!parent) { fprintf(stderr, "no parent frame\n"); return 1; }
  fprintf(stderr, "syncing 0x%lx to frame 0x%lx (offsets %d,%d)\n",
          (unsigned long)child, (unsigned long)parent, dx, dy);
  for (;;) {
    XWindowAttributes fa, ca;
    if (XGetWindowAttributes(d, parent, &fa) && XGetWindowAttributes(d, child, &ca)) {
      int w = fa.width - dx, h = fa.height - dy;
      if (w > 50 && h > 50) {
        int changed = 0;
        if (w != ca.width || h != ca.height) {
          XResizeWindow(d, child, (unsigned)w, (unsigned)h);
          changed = 1;
        }
        /* frame changed since last pass -> force a full repaint of the client */
        if (fa.width != lastW || fa.height != lastH) {
          XClearArea(d, child, 0, 0, 0, 0, True);
          lastW = fa.width; lastH = fa.height;
          XSync(d, False);
          fprintf(stderr, "frame %dx%d -> client %dx%d (repaint forced)\n",
                  fa.width, fa.height, w, h);
        }
      }
    }
    usleep(200000);
  }
  return 0;
}
C
gcc /tmp/x11-window-sync.c -o "$BIN" -lX11 || { echo "build failed (need gcc + libX11-devel)" >&2; exit 1; }
exec "$BIN" "$NAME" "$DX" "$DY"
