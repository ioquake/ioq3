/*
 * sdl_gcmouse.h - raw (unaccelerated) mouse deltas on macOS via GCMouse.
 * Plain C interface so sdl_input.c needs no Objective-C.
 */
#ifndef SDL_GCMOUSE_H
#define SDL_GCMOUSE_H

void IN_GCMouse_Init(void);
void IN_GCMouse_Shutdown(void);

/* Non-zero if at least one GCMouse device is currently connected. */
int  IN_GCMouse_Available(void);

/* Drop any accumulated motion (call when mouse capture starts). */
void IN_GCMouse_Reset(void);

/* Fetch whole-pixel deltas accumulated since the last call.
 * Fractions are carried over. Returns non-zero if dx or dy is non-zero. */
int  IN_GCMouse_Poll(int *dx, int *dy);

void IN_MacSetHideMenuBar(int hide);

#endif
