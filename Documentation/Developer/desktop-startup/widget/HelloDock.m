#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <stdint.h>

@interface HelloController : NSObject <RunLoopEvents>
{
  Display *actionDisplay;
  Window actionWindow;
  Atom actionAtom;
  BOOL greetingPending;
}
- (void)requestGreeting:(id)sender;
- (void)showGreeting:(id)sender;
- (void)stopWatchingDock;
@end

@implementation HelloController
- (void)applicationDidFinishLaunching:(NSNotification *)notification
{
  NSWindow *icon = [NSApp iconWindow];
  NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 64, 64)];
  [button setTitle:@"Hello"];
  [button setTarget:self];
  [button setAction:@selector(requestGreeting:)];
  [icon setContentSize:NSMakeSize(64, 64)];
  [icon setContentView:button];
  [button release];
  [icon display];

  actionDisplay = XOpenDisplay(NULL);
  if (actionDisplay != NULL) {
    actionWindow = XCreateSimpleWindow(actionDisplay, DefaultRootWindow(actionDisplay),
                                        0, 0, 1, 1, 0, 0, 0);
    actionAtom = XInternAtom(actionDisplay, "_NEXTSPACE_DOCK_ACTION", False);
    XSync(actionDisplay, False);

    NSRunLoop *loop = [NSRunLoop currentRunLoop];
    void *descriptor = (void *)(intptr_t)ConnectionNumber(actionDisplay);
    [loop addEvent:descriptor type:ET_RDESC watcher:self forMode:NSDefaultRunLoopMode];
    [loop addEvent:descriptor type:ET_RDESC watcher:self forMode:NSModalPanelRunLoopMode];

    GSDisplayServer *server = GSCurrentServer();
    Display *backendDisplay = [server serverDevice];
    Window iconWindow = (Window)[server windowDevice:[icon windowNumber]];
    Atom property = XInternAtom(backendDisplay, "_NEXTSPACE_DOCK_ACTION_WINDOW", False);
    XChangeProperty(backendDisplay, iconWindow, property, XA_WINDOW, 32,
                    PropModeReplace, (unsigned char *)&actionWindow, 1);
    XFlush(backendDisplay);
  }

  [self requestGreeting:nil];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)application
                     hasVisibleWindows:(BOOL)visible
{
  [self requestGreeting:nil];
  return NO;
}

- (void)receivedEvent:(void *)data type:(RunLoopEventType)type
                extra:(void *)extra forMode:(NSString *)mode
{
  while (XPending(actionDisplay)) {
    XEvent event;
    XNextEvent(actionDisplay, &event);
    if (event.type == ClientMessage && event.xclient.window == actionWindow &&
        event.xclient.message_type == actionAtom && event.xclient.format == 32)
      [self requestGreeting:nil];
  }
}

- (void)requestGreeting:(id)sender
{
  if (greetingPending)
    return;
  greetingPending = YES;
  [self performSelector:@selector(showGreeting:) withObject:nil afterDelay:0];
}

- (void)showGreeting:(id)sender
{
  NSRunAlertPanel(@"HelloDock", @"Hello, World.", @"OK", nil, nil);
  greetingPending = NO;
}

- (void)applicationWillTerminate:(NSNotification *)notification
{
  [self stopWatchingDock];
}

- (void)stopWatchingDock
{
  [NSObject cancelPreviousPerformRequestsWithTarget:self];
  if (actionDisplay == NULL)
    return;

  NSRunLoop *loop = [NSRunLoop currentRunLoop];
  void *descriptor = (void *)(intptr_t)ConnectionNumber(actionDisplay);
  [loop removeEvent:descriptor type:ET_RDESC forMode:NSDefaultRunLoopMode all:YES];
  [loop removeEvent:descriptor type:ET_RDESC forMode:NSModalPanelRunLoopMode all:YES];
  XCloseDisplay(actionDisplay);
  actionDisplay = NULL;
}
@end

int main(void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  XInitThreads();
  [NSApplication sharedApplication];

  HelloController *controller = [HelloController new];
  [NSApp setDelegate:controller];
  NSMenu *menu = [[NSMenu alloc] initWithTitle:@"HelloDock"];
  id<NSMenuItem> hello = [menu addItemWithTitle:@"Say Hello"
                                    action:@selector(requestGreeting:) keyEquivalent:@"h"];
  [hello setTarget:controller];
  [menu addItemWithTitle:@"Quit" action:@selector(terminate:) keyEquivalent:@"q"];
  [NSApp setMainMenu:menu];
  [menu release];

  [NSApp run];
  [controller stopWatchingDock];
  [NSApp setDelegate:nil];
  [controller release];
  [pool drain];
  return 0;
}
