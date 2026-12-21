/* C + Cocoa でウィンドウを出す。-DWITH_TEXT なら文字を描く (rc=0)、無ければ空のウィンドウ (rc=12) */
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
    MSG(win, S("makeKeyAndOrderFront:"), (id)0);
    ((void (*)(id, SEL, BOOL))objc_msgSend)(app, S("activateIgnoringOtherApps:"), YES);
    MSG(app, S("run"));
    return 0;
}
