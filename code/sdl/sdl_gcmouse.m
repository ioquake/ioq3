/*
 * sdl_gcmouse.m - raw mouse input for ioq3 on macOS using GameController.framework.
 *
 * Build with ARC (-fobjc-arc), link -framework GameController, macOS 11+ API
 * (consider requiring 14+, as SDL3 does, because of reported MacBook trouble
 * with GCMouse on Monterey/Ventura).
 *
 * UNTESTED: written without access to a Mac. Verify against the SDK headers.
 */
#import <Foundation/Foundation.h>
#import <GameController/GameController.h>
#import <AppKit/AppKit.h>
#include <os/lock.h>

#include "sdl_gcmouse.h"

static os_unfair_lock s_lock = OS_UNFAIR_LOCK_INIT;
static float s_accumX = 0.0f;
static float s_accumY = 0.0f;

static dispatch_queue_t s_queue = nil;
static id s_connectObserver = nil;
static id s_disconnectObserver = nil;
static volatile int s_mouseCount = 0;
static int s_initialized = 0;

static void GCM_Attach(GCMouse *mouse)
{
	if (!mouse || !mouse.mouseInput)
		return;

	// Deliver on our own serial queue so we don't depend on the main run
	// loop being serviced while SDL pumps events. (Verify the property
	// exists in your SDK; if not, remove this line and rely on the default.)
	mouse.handlerQueue = s_queue;

	mouse.mouseInput.mouseMovedHandler = ^(GCMouseInput *input, float deltaX, float deltaY) {
		(void)input;
		os_unfair_lock_lock(&s_lock);
		s_accumX += deltaX;
		// GCMouse reports +Y as up; Quake/SDL expect +Y as down.
		// VERIFY on hardware: if looking up pitches down, flip this sign.
		s_accumY -= deltaY;
		os_unfair_lock_unlock(&s_lock);
	};
}

static void GCM_Detach(GCMouse *mouse)
{
	if (mouse && mouse.mouseInput)
		mouse.mouseInput.mouseMovedHandler = nil;
}

static void GCM_RefreshCount(void)
{
	s_mouseCount = (int)[[GCMouse mice] count];
}

void IN_GCMouse_Init(void)
{
	if (s_initialized)
		return;

	if (@available(macOS 11.0, *)) {
		s_queue = dispatch_queue_create("ioq3.gcmouse", DISPATCH_QUEUE_SERIAL);

		NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

		s_connectObserver = [center addObserverForName:GCMouseDidConnectNotification
		                                        object:nil
		                                         queue:nil
		                                    usingBlock:^(NSNotification *note) {
			GCM_Attach((GCMouse *)note.object);
			GCM_RefreshCount();
		}];

		s_disconnectObserver = [center addObserverForName:GCMouseDidDisconnectNotification
		                                           object:nil
		                                            queue:nil
		                                       usingBlock:^(NSNotification *note) {
			GCM_Detach((GCMouse *)note.object);
			GCM_RefreshCount();
		}];

		for (GCMouse *mouse in [GCMouse mice])
			GCM_Attach(mouse);
		GCM_RefreshCount();

		s_initialized = 1;
	}
}

void IN_GCMouse_Shutdown(void)
{
	if (!s_initialized)
		return;

	NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
	if (s_connectObserver)    [center removeObserver:s_connectObserver];
	if (s_disconnectObserver) [center removeObserver:s_disconnectObserver];
	s_connectObserver = nil;
	s_disconnectObserver = nil;

	for (GCMouse *mouse in [GCMouse mice])
		GCM_Detach(mouse);

	s_mouseCount = 0;
	s_initialized = 0;
	IN_GCMouse_Reset();
}

int IN_GCMouse_Available(void)
{
	return s_initialized && s_mouseCount > 0;
}

void IN_GCMouse_Reset(void)
{
	os_unfair_lock_lock(&s_lock);
	s_accumX = 0.0f;
	s_accumY = 0.0f;
	os_unfair_lock_unlock(&s_lock);
}

int IN_GCMouse_Poll(int *dx, int *dy)
{
	int ix, iy;

	os_unfair_lock_lock(&s_lock);
	ix = (int)s_accumX;   // truncates toward zero
	iy = (int)s_accumY;
	s_accumX -= (float)ix; // keep the fractional remainder
	s_accumY -= (float)iy;
	os_unfair_lock_unlock(&s_lock);

	*dx = ix;
	*dy = iy;
	return (ix != 0 || iy != 0);
}

void IN_MacSetHideMenuBar(int hide)
{
	@autoreleasepool {
		NSApplicationPresentationOptions opts = NSApplicationPresentationDefault;
		if (hide)
			opts = NSApplicationPresentationHideDock | NSApplicationPresentationHideMenuBar;
		[NSApp setPresentationOptions:opts];
	}
}
