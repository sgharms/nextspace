/* GPL-2.0-or-later. */
#import "TerminalGlyphRenderer.h"
#include <fontconfig/fontconfig.h>
#include <math.h>

@implementation TerminalGlyphRenderer
- (id)init
{
  if (!(self = [super init])) return nil;
  if (FT_Init_FreeType(&library)) { [self release]; return nil; }
  images = [NSMutableDictionary new];
  return self;
}
- (void)dealloc
{
  [images release];
  if (library) FT_Done_FreeType(library);
  [super dealloc];
}

- (NSImage *)imageForString:(NSString *)text font:(NSFont *)font
                  cellSize:(NSSize)cellSize baseline:(CGFloat)baseline
                   columns:(NSUInteger)columns color:(NSColor *)color
{
  if (![text length] || !columns || cellSize.width <= 0 || cellSize.height <= 0) return nil;
  color = [color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  NSString *key = [NSString stringWithFormat:@"%@/%@/%g/%g/%g/%g/%lu/%@",
      text, [font fontName], [font pointSize], cellSize.width, cellSize.height,
      baseline, (unsigned long)columns, color];
  NSImage *cached = [images objectForKey:key];
  if (cached) return cached;

  NSData *utf32 = [text dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  const uint32_t *scalars = [utf32 bytes];
  NSUInteger count = [utf32 length] / sizeof(uint32_t);
  if (!count) return nil;
  FcCharSet *charset = FcCharSetCreate();
  for (NSUInteger i = 0; i < count; i++) FcCharSetAddChar(charset, scalars[i]);
  FcPattern *pattern = FcPatternCreate();
  FcPatternAddString(pattern, FC_FAMILY, (const FcChar8 *)[[font familyName] UTF8String]);
  FcPatternAddCharSet(pattern, FC_CHARSET, charset);
  FcPatternAddDouble(pattern, FC_PIXEL_SIZE, [font pointSize]);
  FcPatternAddInteger(pattern, FC_WEIGHT,
      ([[NSFontManager sharedFontManager] traitsOfFont:font] & NSBoldFontMask) ? FC_WEIGHT_BOLD : FC_WEIGHT_REGULAR);
  FcConfigSubstitute(NULL, pattern, FcMatchPattern);
  FcDefaultSubstitute(pattern);
  FcResult result;
  FcPattern *match = FcFontMatch(NULL, pattern, &result);
  FcCharSetDestroy(charset);
  FcPatternDestroy(pattern);
  FcChar8 *file = NULL;
  int faceIndex = 0;
  FT_Face face = NULL;
  if (!match || FcPatternGetString(match, FC_FILE, 0, &file) != FcResultMatch) {
    if (match) FcPatternDestroy(match);
    return nil;
  }
  FcPatternGetInteger(match, FC_INDEX, 0, &faceIndex);
  FT_Error error = FT_New_Face(library, (const char *)file, faceIndex, &face);
  FcPatternDestroy(match);
  if (error) return nil;
  FT_Select_Charmap(face, FT_ENCODING_UNICODE);
  FT_Set_Pixel_Sizes(face, 0, MAX(1, lround([font pointSize])));
  FT_UInt glyph = FT_Get_Char_Index(face, scalars[0]);
  if (!glyph || FT_Load_Glyph(face, glyph, FT_LOAD_DEFAULT) ||
      FT_Render_Glyph(face->glyph, FT_RENDER_MODE_NORMAL)) {
    FT_Done_Face(face);
    return nil;
  }

  NSInteger width = ceil(cellSize.width * columns), height = ceil(cellSize.height);
  NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc]
      initWithBitmapDataPlanes:NULL pixelsWide:width pixelsHigh:height
      bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
      colorSpaceName:NSCalibratedRGBColorSpace bitmapFormat:NSAlphaNonpremultipliedBitmapFormat
      bytesPerRow:width * 4 bitsPerPixel:32];
  unsigned char *pixels = [bitmap bitmapData];
  memset(pixels, 0, width * height * 4);
  FT_GlyphSlot slot = face->glyph;
  FT_Bitmap *source = &slot->bitmap;
  NSInteger left = MAX(0, (width - (slot->advance.x / 64)) / 2) + slot->bitmap_left;
  NSInteger top = height - lround(baseline) - slot->bitmap_top;
  for (unsigned y = 0; y < source->rows; y++) {
    NSInteger dy = top + y;
    if (dy < 0 || dy >= height) continue;
    const unsigned char *row = source->buffer +
        (source->pitch >= 0 ? y : source->rows - 1 - y) * abs(source->pitch);
    for (unsigned x = 0; x < source->width; x++) {
      NSInteger dx = left + x;
      if (dx < 0 || dx >= width) continue;
      unsigned alpha = source->pixel_mode == FT_PIXEL_MODE_MONO ?
          ((row[x / 8] & (0x80 >> (x % 8))) ? 255 : 0) : row[x];
      unsigned char *destination = pixels + (dy * width + dx) * 4;
      destination[0] = lround([color redComponent] * 255);
      destination[1] = lround([color greenComponent] * 255);
      destination[2] = lround([color blueComponent] * 255);
      destination[3] = alpha;
    }
  }
  FT_Done_Face(face);
  NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(width, height)];
  [image addRepresentation:bitmap];
  [bitmap release];
  if ([images count] >= 256) [images removeAllObjects];
  [images setObject:image forKey:key];
  return [image autorelease];
}
@end
