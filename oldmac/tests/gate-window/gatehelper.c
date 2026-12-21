/* gatehelper: GUI セッションの中で、指定 pid のウィンドウが出ているかを判定する。
 * 使い方 (open 経由で起動する): gatehelper <pid> <待つ秒> <出力 PNG のパス>
 * 結果は <出力 PNG のパス>.txt に "rc=N 理由" で書く (open は終了コードを返さないため)。
 *   rc=0  PASS: プロセスが生存し、レイヤ 0 のウィンドウがあり、中身が単色でない
 *   rc=3  前提条件エラー: 画面がロック中 / セッション情報が取れない (撮影が止まるため判定しない)
 *   rc=10 プロセスが待つ間に終了した
 *   rc=11 そのプロセスのウィンドウが無い
 *   rc=12 ウィンドウの中身が単色 (何も描かれていない)
 *   rc=13 撮影できなかった
 *   rc=64 引数の誤り */
#include <ApplicationServices/ApplicationServices.h>
#include <ImageIO/ImageIO.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <errno.h>
#include <stdarg.h>

static char g_txt[1100];

static int finish(int rc, const char *fmt, ...) {
    FILE *f = fopen(g_txt, "w");
    va_list ap;
    if (f) {
        fprintf(f, "rc=%d ", rc);
        va_start(ap, fmt); vfprintf(f, fmt, ap); va_end(ap);
        fputc('\n', f); fclose(f);
    }
    return rc;
}

static int screen_locked(void) {
    CFDictionaryRef d = CGSessionCopyCurrentDictionary();
    if (!d) return -1;
    int locked = 0;
    CFTypeRef v = CFDictionaryGetValue(d, CFSTR("CGSSessionScreenIsLocked"));
    if (v && CFGetTypeID(v) == CFBooleanGetTypeID() && CFBooleanGetValue((CFBooleanRef)v)) locked = 1;
    CFRelease(d);
    return locked;
}

static CGWindowID find_window(pid_t pid, int *count) {
    CGWindowID found = 0;
    *count = 0;
    CFArrayRef list = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID);
    if (!list) return 0;
    for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
        CFDictionaryRef w = CFArrayGetValueAtIndex(list, i);
        int owner = 0, layer = -1; long long wid = 0;
        CFNumberGetValue(CFDictionaryGetValue(w, kCGWindowOwnerPID), kCFNumberIntType, &owner);
        CFNumberGetValue(CFDictionaryGetValue(w, kCGWindowLayer), kCFNumberIntType, &layer);
        CFNumberGetValue(CFDictionaryGetValue(w, kCGWindowNumber), kCFNumberLongLongType, &wid);
        if (owner == pid && layer == 0) { (*count)++; if (!found) found = (CGWindowID)wid; }
    }
    CFRelease(list);
    return found;
}

/* 画像を RGBA に描き直し、基準の画素と 8 以上違う画素があれば「単色でない」。
 * kCGWindowImageBoundsIgnoreFraming は影を除くだけでタイトルバーは残る (2026-12-12 実測: 400x200 の
 * ウィンドウが 400x222 で撮れた)。タイトルバーの模様で PASS しないよう、上端 SKIP_TOP 行を除いて見る。 */
#define SKIP_TOP 24
/* 角の丸みは半透明の画素になり、空のウィンドウでも値が揃わない (2026-12-12 実測: 下端の角)。
 * 左右・下も SKIP_EDGE 画素ずつ除く。 */
#define SKIP_EDGE 6
static int is_uniform(CGImageRef img, size_t *w_out, size_t *h_out) {
    size_t w = CGImageGetWidth(img), h = CGImageGetHeight(img);
    *w_out = w; *h_out = h;
    if (w == 0 || h == 0) return 1;
    unsigned char *px = calloc(w * h, 4);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), img);
    int uniform = 1;
    /* CGBitmapContext の画素は上の行から並ぶ。上端 SKIP_TOP 行と、左右・下の SKIP_EDGE を除いた範囲を見る */
    if (h <= SKIP_TOP + SKIP_EDGE + 1 || w <= 2 * SKIP_EDGE + 1) { CGContextRelease(ctx); CGColorSpaceRelease(cs); free(px); return 1; }
    const unsigned char *base = px + (SKIP_TOP * w + SKIP_EDGE) * 4;
    for (size_t y = SKIP_TOP; y < h - SKIP_EDGE && uniform; y++)
        for (size_t x = SKIP_EDGE; x < w - SKIP_EDGE && uniform; x++)
            for (int c = 0; c < 3; c++)
                if (abs((int)px[(y * w + x) * 4 + c] - (int)base[c]) >= 8) { uniform = 0; break; }
    CGContextRelease(ctx); CGColorSpaceRelease(cs); free(px);
    return uniform;
}

int main(int argc, char **argv) {
    if (argc != 4) return 64;
    pid_t pid = (pid_t)atoi(argv[1]);
    int wait_s = atoi(argv[2]);
    const char *png = argv[3];
    snprintf(g_txt, sizeof g_txt, "%s.txt", png);
    if (pid <= 0 || wait_s < 0) return finish(64, "引数の誤り");

    int lk = screen_locked();
    if (lk < 0) return finish(3, "前提条件エラー: セッション情報が取れない (GUI セッション外で起動された)");
    if (lk > 0) return finish(3, "前提条件エラー: 画面がロック中");

    sleep((unsigned)wait_s);  /* 判定の定義上「N 秒後も生きているか」を見るので待つ */

    if (kill(pid, 0) != 0 && errno == ESRCH) return finish(10, "pid %d は %d 秒以内に終了した", pid, wait_s);

    int n = 0;
    CGWindowID wid = find_window(pid, &n);
    if (!wid) return finish(11, "pid %d のレイヤ 0 のウィンドウが無い", pid);

    CGImageRef img = CGWindowListCreateImage(CGRectNull, kCGWindowListOptionIncludingWindow, wid,
                                             kCGWindowImageBoundsIgnoreFraming);
    if (!img) return finish(13, "ウィンドウ %u を撮影できない", wid);
    size_t w, h;
    int uni = is_uniform(img, &w, &h);
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)png, strlen(png), false);
    CGImageDestinationRef d = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
    if (d) { CGImageDestinationAddImage(d, img, NULL); CGImageDestinationFinalize(d); CFRelease(d); }
    CFRelease(url); CGImageRelease(img);
    if (uni) return finish(12, "ウィンドウ %u (%zux%zu) の中身が単色", wid, w, h);
    return finish(0, "PASS: pid %d のウィンドウ %u (%zux%zu、%d 枚) に中身がある", pid, wid, w, h, n);
}
