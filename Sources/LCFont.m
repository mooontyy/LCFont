// LCFont.m — LiveContainer custom font tweak (v1.0)
//
// Put a .ttf or .otf font file in LiveContainer's Documents folder:
//   Documents/Fonts/YourFont.ttf   (first font file found, alphabetical)
// or
//   Documents/LCFont.ttf           (or LCFont.otf)
// using the Files app, then restart LiveContainer.
//
// The tweak registers that font with CoreText and redirects UIFont's
// system-font creation methods to it, preserving size and weight/traits
// as closely as the font family allows. If no font file is found, the
// tweak does nothing at all and the system font is used everywhere.

#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>
#import <objc/runtime.h>

static NSString *LCFontFamilyName = nil;
static NSMutableDictionary<NSString *, UIFont *> *LCFontCache = nil;
static NSLock *LCFontLock = nil;

// ---------------------------------------------------------------- font file

static NSString *LCFontFindFontFile(void) {
    NSArray<NSString *> *docs = NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES);
    if (docs.count == 0) return nil;
    NSString *documents = docs.firstObject;
    NSFileManager *fm = [NSFileManager defaultManager];

    // 1) Documents/Fonts/ — first .ttf/.otf file, alphabetical order.
    NSString *fontsDir = [documents stringByAppendingPathComponent:@"Fonts"];
    NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:fontsDir error:nil];
    entries = [entries sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    for (NSString *name in entries) {
        NSString *ext = name.pathExtension.lowercaseString;
        if ([ext isEqualToString:@"ttf"] || [ext isEqualToString:@"otf"]) {
            return [fontsDir stringByAppendingPathComponent:name];
        }
    }

    // 2) Documents/LCFont.ttf or Documents/LCFont.otf
    for (NSString *name in @[@"LCFont.ttf", @"LCFont.otf"]) {
        NSString *path = [documents stringByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:path]) return path;
    }
    return nil;
}

static BOOL LCFontRegisterFile(NSString *path) {
    NSURL *url = [NSURL fileURLWithPath:path];
    CFErrorRef error = NULL;
    BOOL ok = CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url,
                                               kCTFontManagerScopeProcess,
                                               &error);
    if (!ok && error) {
        // Already-registered is fine (e.g. tweak loaded twice).
        CFRelease(error);
    }
    NSArray *descriptors = (__bridge_transfer NSArray *)
        CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url);
    for (id obj in descriptors) {
        CTFontDescriptorRef desc = (__bridge CTFontDescriptorRef)obj;
        NSString *family = (__bridge_transfer NSString *)
            CTFontDescriptorCopyAttribute(desc, kCTFontFamilyNameAttribute);
        if (family.length > 0) {
            LCFontFamilyName = [family copy];
            return YES;
        }
    }
    return NO;
}

// ---------------------------------------------------------------- font maker

static UIFont *LCFontMake(CGFloat size, UIFontWeight weight,
                          UIFontDescriptorSymbolicTraits traits) {
    if (LCFontFamilyName.length == 0 || size <= 0) return nil;
    NSString *key = [NSString stringWithFormat:@"%.2f|%.3f|%u",
                     size, weight, (unsigned)traits];
    [LCFontLock lock];
    UIFont *cached = LCFontCache[key];
    [LCFontLock unlock];
    if (cached) return cached;

    UIFont *font = nil;
    @try {
        NSDictionary *attrs = @{
            UIFontDescriptorFamilyAttribute: LCFontFamilyName,
            UIFontDescriptorTraitsAttribute: @{
                UIFontDescriptorWeightTrait: @(weight),
                UIFontDescriptorSymbolicTrait: @(traits),
            },
        };
        UIFontDescriptor *desc =
            [UIFontDescriptor fontDescriptorWithFontAttributes:attrs];
        if (traits != 0) {
            UIFontDescriptor *withTraits =
                [desc fontDescriptorWithSymbolicTraits:traits];
            if (withTraits) desc = withTraits;
        }
        font = [UIFont fontWithDescriptor:desc size:size];
        // If the family didn't resolve (fell back to a system family),
        // treat it as failure so callers keep the real system font.
        if (font && ![font.familyName isEqualToString:LCFontFamilyName]) {
            font = nil;
        }
    } @catch (NSException *e) {
        font = nil;
    }

    if (font) {
        [LCFontLock lock];
        LCFontCache[key] = font;
        [LCFontLock unlock];
    }
    return font;
}

// ------------------------------------------------------------------- hooks
// Original implementations, saved before swizzling.

typedef UIFont *(*LCFontSizeIMP)(id, SEL, CGFloat);
typedef UIFont *(*LCFontSizeWeightIMP)(id, SEL, CGFloat, UIFontWeight);
typedef UIFont *(*LCFontStyleIMP)(id, SEL, UIFontTextStyle);
typedef UIFont *(*LCFontStyleTraitsIMP)(id, SEL, UIFontTextStyle, UITraitCollection *);

static LCFontSizeIMP       orig_systemFontOfSize;
static LCFontSizeWeightIMP orig_systemFontOfSizeWeight;
static LCFontSizeIMP       orig_boldSystemFontOfSize;
static LCFontSizeIMP       orig_italicSystemFontOfSize;
static LCFontSizeWeightIMP orig_monospacedSystemFontOfSizeWeight;
static LCFontSizeWeightIMP orig_monospacedDigitSystemFontOfSizeWeight;
static LCFontStyleIMP      orig_preferredFontForTextStyle;
static LCFontStyleTraitsIMP orig_preferredFontForTextStyleTraits;

static UIFont *lc_systemFontOfSize(id self, SEL _cmd, CGFloat size) {
    return LCFontMake(size, UIFontWeightRegular, 0)
        ?: orig_systemFontOfSize(self, _cmd, size);
}

static UIFont *lc_systemFontOfSizeWeight(id self, SEL _cmd, CGFloat size,
                                         UIFontWeight weight) {
    UIFontDescriptorSymbolicTraits traits =
        (weight >= UIFontWeightSemibold) ? UIFontDescriptorTraitBold : 0;
    return LCFontMake(size, weight, traits)
        ?: orig_systemFontOfSizeWeight(self, _cmd, size, weight);
}

static UIFont *lc_boldSystemFontOfSize(id self, SEL _cmd, CGFloat size) {
    return LCFontMake(size, UIFontWeightBold, UIFontDescriptorTraitBold)
        ?: orig_boldSystemFontOfSize(self, _cmd, size);
}

static UIFont *lc_italicSystemFontOfSize(id self, SEL _cmd, CGFloat size) {
    return LCFontMake(size, UIFontWeightRegular, UIFontDescriptorTraitItalic)
        ?: orig_italicSystemFontOfSize(self, _cmd, size);
}

static UIFont *lc_monospacedSystemFontOfSizeWeight(id self, SEL _cmd,
                                                   CGFloat size,
                                                   UIFontWeight weight) {
    // Keep the real monospaced font: code/numbers stay aligned.
    return orig_monospacedSystemFontOfSizeWeight(self, _cmd, size, weight);
}

static UIFont *lc_monospacedDigitSystemFontOfSizeWeight(id self, SEL _cmd,
                                                        CGFloat size,
                                                        UIFontWeight weight) {
    return LCFontMake(size, weight,
                      weight >= UIFontWeightSemibold
                          ? UIFontDescriptorTraitBold : 0)
        ?: orig_monospacedDigitSystemFontOfSizeWeight(self, _cmd, size, weight);
}

static UIFont *LCFontFromPreferred(UIFont *original) {
    if (!original) return nil;
    UIFontDescriptor *desc = original.fontDescriptor;
    NSNumber *weightNum =
        desc.fontAttributes[UIFontDescriptorTraitsAttribute]
                           [UIFontDescriptorWeightTrait];
    UIFontWeight weight = weightNum ? weightNum.doubleValue
                                    : UIFontWeightRegular;
    UIFontDescriptorSymbolicTraits traits =
        desc.symbolicTraits &
        (UIFontDescriptorTraitBold | UIFontDescriptorTraitItalic);
    if (weight >= UIFontWeightSemibold) traits |= UIFontDescriptorTraitBold;
    return LCFontMake(original.pointSize, weight, traits) ?: original;
}

static UIFont *lc_preferredFontForTextStyle(id self, SEL _cmd,
                                            UIFontTextStyle style) {
    return LCFontFromPreferred(orig_preferredFontForTextStyle(self, _cmd, style));
}

static UIFont *lc_preferredFontForTextStyleTraits(id self, SEL _cmd,
                                                  UIFontTextStyle style,
                                                  UITraitCollection *traits) {
    return LCFontFromPreferred(
        orig_preferredFontForTextStyleTraits(self, _cmd, style, traits));
}

static void LCFontSwizzle(SEL selector, IMP replacement, IMP *originalOut) {
    Method method = class_getClassMethod([UIFont class], selector);
    if (!method) return;
    *originalOut = method_getImplementation(method);
    method_setImplementation(method, replacement);
}

static void LCFontInstallHooks(void) {
    LCFontSwizzle(@selector(systemFontOfSize:),
                  (IMP)lc_systemFontOfSize,
                  (IMP *)&orig_systemFontOfSize);
    LCFontSwizzle(@selector(systemFontOfSize:weight:),
                  (IMP)lc_systemFontOfSizeWeight,
                  (IMP *)&orig_systemFontOfSizeWeight);
    LCFontSwizzle(@selector(boldSystemFontOfSize:),
                  (IMP)lc_boldSystemFontOfSize,
                  (IMP *)&orig_boldSystemFontOfSize);
    LCFontSwizzle(@selector(italicSystemFontOfSize:),
                  (IMP)lc_italicSystemFontOfSize,
                  (IMP *)&orig_italicSystemFontOfSize);
    LCFontSwizzle(@selector(monospacedSystemFontOfSize:weight:),
                  (IMP)lc_monospacedSystemFontOfSizeWeight,
                  (IMP *)&orig_monospacedSystemFontOfSizeWeight);
    LCFontSwizzle(@selector(monospacedDigitSystemFontOfSize:weight:),
                  (IMP)lc_monospacedDigitSystemFontOfSizeWeight,
                  (IMP *)&orig_monospacedDigitSystemFontOfSizeWeight);
    LCFontSwizzle(@selector(preferredFontForTextStyle:),
                  (IMP)lc_preferredFontForTextStyle,
                  (IMP *)&orig_preferredFontForTextStyle);
    LCFontSwizzle(@selector(preferredFontForTextStyle:compatibleWithTraitCollection:),
                  (IMP)lc_preferredFontForTextStyleTraits,
                  (IMP *)&orig_preferredFontForTextStyleTraits);
}

// ------------------------------------------------------------------- entry

__attribute__((constructor))
static void LCFontEntry(void) {
    @try {
        NSString *path = LCFontFindFontFile();
        if (!path) return;               // No font file: do nothing.
        if (!LCFontRegisterFile(path)) return;
        LCFontCache = [NSMutableDictionary dictionary];
        LCFontLock = [[NSLock alloc] init];
        LCFontInstallHooks();
        NSLog(@"[LCFont] Using font family '%@' from %@",
              LCFontFamilyName, path.lastPathComponent);
    } @catch (NSException *e) {
        // Never crash the host because of a font.
    }
}
