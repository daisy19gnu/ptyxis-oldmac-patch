/* oldmac-appkit-compat.h: macOS 10.12 以降の SDK で付いた AppKit の名前を、10.11 にあるもので置き換える
 *
 * 第 1 部: 10.12 で改名された定数・型 (値は同じで名前だけが違う)
 * 第 2 部: 10.13/10.14 で付いた型の別名と文字列定数 (中身は 10.11 にある NSString * と UTI)
 *
 * なぜ: OS X 10.11 のヘッダには 10.12 で付いた新しい名前 (NSEventTypeKeyDown 等) が無い。値は同じで名前だけが違う。
 * GTK 4.24.2 と Pango 1.58.3 が使うもののうち、10.11 に無く 10.12 の SDK にあるのはこの 34 個
 * (2026-12-12 実測。scripts/build.sh が -include で全ファイルに読み込ませる)。
 * 古くなったら: 新しい版の GTK/Pango で "undeclared identifier 'NS...'" が出たらここへ足す。
 * 値の一致は tests/compat/test-appkit-names.sh で 10.12 の SDK と照合する。
 * マクロだけで、ヘッダは読み込まない (C のファイルにも害が無いように)。
 */
#ifndef OLDMAC_APPKIT_1012_NAMES_H
#define OLDMAC_APPKIT_1012_NAMES_H
#define OLDMAC_APPKIT_COMPAT_H
#if defined(__APPLE__) && !defined(OLDMAC_NO_COMPAT)
/* NSEvent.h: NSEventType */
#define NSEventTypeLeftMouseDown       NSLeftMouseDown
#define NSEventTypeLeftMouseUp         NSLeftMouseUp
#define NSEventTypeRightMouseDown      NSRightMouseDown
#define NSEventTypeRightMouseUp        NSRightMouseUp
#define NSEventTypeMouseMoved          NSMouseMoved
#define NSEventTypeLeftMouseDragged    NSLeftMouseDragged
#define NSEventTypeRightMouseDragged   NSRightMouseDragged
#define NSEventTypeMouseEntered        NSMouseEntered
#define NSEventTypeMouseExited         NSMouseExited
#define NSEventTypeKeyDown             NSKeyDown
#define NSEventTypeKeyUp               NSKeyUp
#define NSEventTypeFlagsChanged        NSFlagsChanged
#define NSEventTypeAppKitDefined       NSAppKitDefined
#define NSEventTypeApplicationDefined  NSApplicationDefined
#define NSEventTypeScrollWheel         NSScrollWheel
#define NSEventTypeTabletProximity     NSTabletProximity
#define NSEventTypeOtherMouseDown      NSOtherMouseDown
#define NSEventTypeOtherMouseUp        NSOtherMouseUp
#define NSEventTypeOtherMouseDragged   NSOtherMouseDragged
/* NSEvent.h: NSEventMask / NSEventSubtype / NSEventModifierFlags */
#define NSEventMaskAny                       NSAnyEventMask
#define NSEventSubtypeApplicationDeactivated NSApplicationDeactivatedEventType
#define NSEventSubtypeTabletPoint            NSTabletPointEventSubtype
#define NSEventModifierFlagCapsLock          NSAlphaShiftKeyMask
#define NSEventModifierFlagShift             NSShiftKeyMask
#define NSEventModifierFlagControl           NSControlKeyMask
#define NSEventModifierFlagOption            NSAlternateKeyMask
#define NSEventModifierFlagCommand           NSCommandKeyMask
/* NSWindow.h: NSWindowStyleMask (10.11 では NSUInteger の無名 enum) */
#define NSWindowStyleMask                    NSUInteger
#define NSWindowStyleMaskBorderless          NSBorderlessWindowMask
#define NSWindowStyleMaskTitled              NSTitledWindowMask
#define NSWindowStyleMaskClosable            NSClosableWindowMask
#define NSWindowStyleMaskMiniaturizable      NSMiniaturizableWindowMask
#define NSWindowStyleMaskResizable           NSResizableWindowMask
#define NSWindowStyleMaskFullScreen          NSFullScreenWindowMask
#define NSWindowStyleMaskFullSizeContentView NSFullSizeContentViewWindowMask
/* NSEvent.h: NSPointingDeviceType (10.12 で改名。GTK 4.24.2 gdkmacosseat.c:278-287) */
#define NSPointingDeviceTypeUnknown          NSUnknownPointingDevice
#define NSPointingDeviceTypePen              NSPenPointingDevice
#define NSPointingDeviceTypeCursor           NSCursorPointingDevice
#define NSPointingDeviceTypeEraser           NSEraserPointingDevice

/* ---- 第 2 部: 10.13/10.14 の型の別名・文字列定数 ---- */
/* NSPasteboard.h (10.13): typedef NSString *NSPasteboardType。GTK 4.24.2 gdkmacospasteboard*.{c,h} */
#define NSPasteboardType                     NSString *
/* NSPasteboard.h (10.13): 値は UTI の "public.url" / "public.file-url"。10.10 からある kUTTypeURL / kUTTypeFileURL
 * (CoreServices の UTCoreTypes.h) と同じ文字列。tests/compat/test-appkit-names.sh で文字列を照合する */
#define NSPasteboardTypeURL                  ((NSString *)kUTTypeURL)
#define NSPasteboardTypeFileURL              ((NSString *)kUTTypeFileURL)
/* CALayer.h (10.14): typedef NSString *CALayerContentsGravity。GTK 4.24.2 GdkMacosWindow.c */
#define CALayerContentsGravity               NSString *
#endif
#endif
