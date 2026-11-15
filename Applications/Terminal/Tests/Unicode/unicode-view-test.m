#import <AppKit/AppKit.h>
#import "TerminalView.h"
#import "TerminalGlyphRenderer.h"
#include <assert.h>

@interface TerminalView (UnicodeTest)
- (NSString *)_selectionAsString;
@end

int main(int argc, char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  [NSApplication sharedApplication];
  Defaults *preferences = [Defaults shared];
  TerminalView *view = [[TerminalView alloc] initWithPreferences:preferences];
  NSFont *font = [NSFont fontWithName:@"Keith-Medium" size:20];
  TerminalGlyphRenderer *renderer = [TerminalGlyphRenderer new];
  for (NSString *text in @[@"中", @"日", @"한"]) {
    NSImage *image = [renderer imageForString:text font:font
        cellSize:NSMakeSize(12,24) baseline:4 columns:2 color:[NSColor blackColor]];
    assert(image);
    NSBitmapImageRep *bitmap = [[image representations] objectAtIndex:0];
    unsigned char *bytes = [bitmap bitmapData];
    NSUInteger ink = 0;
    for (NSUInteger i=3; i<[bitmap bytesPerRow]*[bitmap pixelsHigh]; i+=4) ink += bytes[i] > 0;
    assert(ink > 10);
  }
  NSString *sample = @"ABC中日한Z";
  NSData *input = [sample dataUsingEncoding:NSUTF8StringEncoding];
  [[view terminalParser] processData:[input bytes] length:[input length]];
  [view setSelectedRange:NSMakeRange(0,10)];
  assert([[view _selectionAsString] isEqualToString:sample]);
  NSPasteboard *pasteboard = [NSPasteboard pasteboardWithName:@"NextSpaceUnicodeTest"];
  [pasteboard declareTypes:@[NSStringPboardType] owner:nil];
  [view writeSelectionToPasteboard:pasteboard types:@[NSStringPboardType]];
  assert([[pasteboard stringForType:NSStringPboardType] isEqualToString:sample]);
  [view setFrameSize:NSMakeSize(800,300)];
  [view setSelectedRange:NSMakeRange(0,10)];
  assert([[view _selectionAsString] isEqualToString:sample]);
  [view setSelectedRange:NSMakeRange(0,0)];
  if (argc > 1) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(300,300,980,360)
        styleMask:NSTitledWindowMask | NSClosableWindowMask backing:NSBackingStoreBuffered defer:NO];
    [window setTitle:@"Terminal Unicode acceptance"];
    [window setContentView:view];
    [window makeKeyAndOrderFront:nil];
    [window display];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:12]];
    [window close];
  }
  puts("PASS: CJK fallback rasterization, two-column cells, Unicode selection and pasteboard");
  [renderer release];
  [view release];
  [pool drain];
  return 0;
}
