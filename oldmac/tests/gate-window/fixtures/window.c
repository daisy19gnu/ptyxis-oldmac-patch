/* C + Cocoa でウィンドウを出す。-DWITH_TEXT なら文字を描く (rc=0)、無ければ空のウィンドウ (rc=12)。
 * -DUNDRAWN なら中身が透明で、ウィンドウのボタンだけがあるウィンドウ (rc=12) */
#include <objc/runtime.h>
#include <objc/message.h>
#include <CoreGraphics/CoreGraphics.h>
typedef id (*msg_id)(id, SEL, ...);
#define MSG ((msg_id)objc_msgSend)
#define CLS(n) ((id)objc_getClass(n))
#define S(n) sel_registerName(n)
int main(void) {
    id app = MSG(CLS("NSApplication"), S("sharedApplication"));
    ((void (*)(id, SEL, long))objc_msgSend)(app, S("setActivationPolicy:"), 0);
    CGRect r = {{300, 300}, {400, 200}};
    id win = ((id (*)(id, SEL, CGRect, unsigned long, unsigned long, BOOL))objc_msgSend)(
        MSG(CLS("NSWindow"), S("alloc")), S("initWithContentRect:styleMask:backing:defer:"), r, 1, 2, NO);
#ifdef WITH_TEXT
    id label = 0;
    /* labelWithString: は 10.12 から。10.11 で呼ぶと例外で異常終了する (nil は返らない) ので、在るか確かめる */
    if (class_getClassMethod((Class)CLS("NSTextField"), S("labelWithString:")))
        label = MSG(CLS("NSTextField"), S("labelWithString:"),
            MSG(CLS("NSString"), S("stringWithUTF8String:"), "gate fixture: text"));
    if (!label) {
        CGRect lr = {{20, 80}, {360, 40}};
        label = ((id (*)(id, SEL, CGRect))objc_msgSend)(MSG(CLS("NSTextField"), S("alloc")), S("initWithFrame:"), lr);
        MSG(label, S("setStringValue:"), MSG(CLS("NSString"), S("stringWithUTF8String:"), "gate fixture: text"));
        ((void (*)(id, SEL, BOOL))objc_msgSend)(label, S("setEditable:"), NO);
    }
    MSG(MSG(win, S("contentView")), S("addSubview:"), label);
#endif
#ifdef UNDRAWN
    /* 描画が終わらない GTK のウィンドウの形: 中身は透明で、AppKit のボタンだけが低い位置に見える */
    ((void (*)(id, SEL, unsigned long))objc_msgSend)(win, S("setStyleMask:"), 1 | 2 | 4 | 8 | (1UL << 15));
    ((void (*)(id, SEL, BOOL))objc_msgSend)(win, S("setTitlebarAppearsTransparent:"), YES);
    ((void (*)(id, SEL, long))objc_msgSend)(win, S("setTitleVisibility:"), 1);
    ((void (*)(id, SEL, BOOL))objc_msgSend)(win, S("setOpaque:"), NO);
    MSG(win, S("setBackgroundColor:"), MSG(CLS("NSColor"), S("clearColor")));
    for (long b = 0; b < 3; b++) {
        CGPoint o = {13 + 20 * b, 172};  /* 上端から 14〜25 行目 (2026-12-24、macOS 15.8.3 の Ptyxis で実測) */
        id button = ((id (*)(id, SEL, long))objc_msgSend)(win, S("standardWindowButton:"), b);
        MSG(MSG(win, S("contentView")), S("addSubview:"), button);
        ((void (*)(id, SEL, CGPoint))objc_msgSend)(button, S("setFrameOrigin:"), o);
    }
#endif
    MSG(win, S("makeKeyAndOrderFront:"), (id)0);
    ((void (*)(id, SEL, BOOL))objc_msgSend)(app, S("activateIgnoringOtherApps:"), YES);
    MSG(app, S("run"));
    return 0;
}
