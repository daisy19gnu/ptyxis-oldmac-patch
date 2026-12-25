/* gatehelper: GUI セッションの中で、指定 pid のウィンドウが出ているかを判定する。
 * 使い方 (open 経由で起動する): gatehelper <pid> <待つ秒> <出力 PNG のパス>
 * 結果は <出力 PNG のパス>.txt に "rc=N 理由" で書く (open は終了コードを返さないため)。
 *   rc=0  PASS: プロセスが生存し、レイヤ 0 のウィンドウがあり、中身が単色でない
 *   rc=3  前提条件エラー: 画面がロック中 / セッション情報が取れない / 画面収録の許可が無い (撮影できないため判定しない)
 *   rc=10 プロセスが待つ間に終了した
 *   rc=11 そのプロセスのウィンドウが無い
 *   rc=12 ウィンドウの中身が単色 (何も描かれていない)
 *   rc=13 撮影できなかった
 *   rc=64 引数の誤り */
#include <ApplicationServices/ApplicationServices.h>
#include <ImageIO/ImageIO.h>
#include <dlfcn.h>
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

/* 画面収録の許可を調べる関数は新しい macOS にだけある。無ければ許可は要らない */
static int capture_denied(void) {
    bool (*preflight)(void) = (bool (*)(void))dlsym(RTLD_DEFAULT, "CGPreflightScreenCaptureAccess");
    return preflight && !preflight();
}

static CGWindowID find_window(pid_t pid, int *count, CGRect *bounds) {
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
        if (owner == pid && layer == 0) { (*count)++; 
            if (!found) {
                found = (CGWindowID)wid;
                CGRectMakeWithDictionaryRepresentation(CFDictionaryGetValue(w, kCGWindowBounds), bounds);
            }
        }
    }
    CFRelease(list);
    return found;
}

/* 画像を RGBA に描き直し、基準の画素と 8 以上違う画素があれば「単色でない」。
 * kCGWindowImageBoundsIgnoreFraming は影を除くだけでタイトルバーは残る (2026-12-12 実測: 400x200 の
 * ウィンドウが 400x222 で撮れた)。タイトルバーの模様で PASS しないよう、上端 SKIP_TOP 行を除いて見る。 */
#define SKIP_TOP 24
/* 角の丸みは半透明の画素になり、空のウィンドウでも値が揃わない (2026-12-12 実測: 下端の角)。
 * 左右・下も SKIP_EDGE ずつ除く (どちらも単位は点)。 */
#define SKIP_EDGE 6

/* 左上のウィンドウのボタンは AppKit が描き、アプリの中身が無くても見える。位置は macOS の版と画面の
 * 倍率で変わるので、座標を決めずに画素から探す: 左上にある、同じ大きさで同じ高さに等間隔で並ぶ 3 つの
 * かたまり。見つかれば diff から消す。長さの単位は点 (scale = 1 点あたりの画素数)。 */
typedef struct { size_t x0, y0, x1, y1; int id; } Blob;
static int near(size_t a, size_t b, size_t d) { return a > b ? a - b <= d : b - a <= d; }

/* (x,y) とつながる画素に番号 id を付け、範囲を返す */
static Blob fill_blob(int *diff, size_t w, size_t h, size_t x, size_t y, int id, size_t *stack) {
    Blob b = {x, y, x, y, id};
    size_t n = 0;
    diff[y * w + x] = id; stack[n++] = y * w + x;
    while (n) {
        size_t p = stack[--n], px = p % w, py = p / w;
        if (px < b.x0) b.x0 = px;
        if (px > b.x1) b.x1 = px;
        if (py < b.y0) b.y0 = py;
        if (py > b.y1) b.y1 = py;
        if (px > 0     && diff[p - 1] == 1) { diff[p - 1] = id; stack[n++] = p - 1; }
        if (px + 1 < w && diff[p + 1] == 1) { diff[p + 1] = id; stack[n++] = p + 1; }
        if (py > 0     && diff[p - w] == 1) { diff[p - w] = id; stack[n++] = p - w; }
        if (py + 1 < h && diff[p + w] == 1) { diff[p + w] = id; stack[n++] = p + w; }
    }
    return b;
}

static void remove_buttons(int *diff, size_t w, size_t h, size_t scale) {
    enum { MAX = 64 };
    Blob c[MAX];
    int n = 0, id = 2;
    size_t *stack = malloc(w * h * sizeof *stack);
    for (size_t x = 0; x < w && x < 120 * scale; x++)  /* 左から順に見るので、c は左端の順に並ぶ */
        for (size_t y = 0; y < h && y < 60 * scale; y++) {
            if (diff[y * w + x] != 1) continue;
            Blob b = fill_blob(diff, w, h, x, y, id++, stack);
            size_t bw = b.x1 - b.x0 + 1, bh = b.y1 - b.y0 + 1;
            if (n < MAX && bw >= 8 * scale && bw <= 20 * scale && near(bw, bh, 2 * scale)) c[n++] = b;
        }
    free(stack);
    for (int i = 0; i < n; i++) for (int j = i + 1; j < n; j++) for (int k = j + 1; k < n; k++) {
        const Blob *a = &c[i], *b = &c[j], *d = &c[k];
        if (!near(a->y0, b->y0, scale) || !near(a->y0, d->y0, scale)) continue;
        if (!near(a->y1, b->y1, scale) || !near(a->y1, d->y1, scale)) continue;
        if (!near(a->x1 - a->x0, b->x1 - b->x0, scale) || !near(a->x1 - a->x0, d->x1 - d->x0, scale)) continue;
        if (!near(b->x0 - a->x0, d->x0 - b->x0, scale) || b->x0 - a->x0 > 40 * scale) continue;
        for (size_t p = 0; p < w * h; p++)
            if (diff[p] == a->id || diff[p] == b->id || diff[p] == d->id) diff[p] = 0;
        return;
    }
}

/* 中身が描かれなくても、タイトルバーの下の横線 1 本は AppKit が描く (macOS 10.13.6 の Ptyxis で実測、
 * 2026-12-25: 上端から 37 行目、高さ 1 画素、全幅)。上から 60 点の中の、1 点以下の高さの全幅の線を diff から消す */
static void remove_line(int *diff, size_t w, size_t h, size_t scale, size_t edge) {
    size_t run = 0;
    for (size_t y = 0; y < h && y <= 60 * scale; y++) {
        size_t x = edge;
        while (x < w - edge && diff[y * w + x]) x++;
        if (x == w - edge) { run++; continue; }
        if (run && run <= scale) memset(diff + (y - run) * w, 0, run * w * sizeof *diff);
        run = 0;
    }
}

static int is_uniform(CGImageRef img, size_t scale, size_t *w_out, size_t *h_out) {
    size_t w = CGImageGetWidth(img), h = CGImageGetHeight(img);
    size_t top = SKIP_TOP * scale, edge = SKIP_EDGE * scale;
    *w_out = w; *h_out = h;
    if (h <= top + edge + 1 || w <= 2 * edge + 1) return 1;
    unsigned char *px = calloc(w * h, 4);
    int *diff = calloc(w * h, sizeof *diff);  /* 0 = 基準と同じ、1 = 違う、2 以上 = かたまりの番号 */
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), img);
    /* CGBitmapContext の画素は上の行から並ぶ。基準は左下の画素。ボタンは上端 SKIP_TOP 行にもかかるので、
     * そこも含めて探してから、SKIP_TOP より下に残った物を見る */
    const unsigned char *base = px + ((h - edge - 1) * w + edge) * 4;
    for (size_t y = edge; y < h - edge; y++)
        for (size_t x = edge; x < w - edge; x++)
            for (int c = 0; c < 3; c++)
                if (abs((int)px[(y * w + x) * 4 + c] - (int)base[c]) >= 8) diff[y * w + x] = 1;
    remove_buttons(diff, w, h, scale);
    remove_line(diff, w, h, scale, edge);
    int uniform = 1;
    for (size_t p = top * w; p < w * h && uniform; p++) if (diff[p]) uniform = 0;
    CGContextRelease(ctx); CGColorSpaceRelease(cs); free(px); free(diff);
    return uniform;
}

/* gatehelper --judge <PNG> <1 点あたりの画素数>: 画像だけを判定する (tests/test_window_judge.sh) */
static int judge_file(const char *png, int scale) {
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)png, strlen(png), false);
    CGImageSourceRef src = CGImageSourceCreateWithURL(url, NULL);
    CGImageRef img = src ? CGImageSourceCreateImageAtIndex(src, 0, NULL) : NULL;
    size_t w, h;
    if (!img || scale < 1) return 64;
    return is_uniform(img, (size_t)scale, &w, &h) ? 12 : 0;
}

int main(int argc, char **argv) {
    if (argc == 4 && strcmp(argv[1], "--judge") == 0) return judge_file(argv[2], atoi(argv[3]));
    if (argc != 4) return 64;
    pid_t pid = (pid_t)atoi(argv[1]);
    int wait_s = atoi(argv[2]);
    const char *png = argv[3];
    snprintf(g_txt, sizeof g_txt, "%s.txt", png);
    if (pid <= 0 || wait_s < 0) return finish(64, "引数の誤り");

    int lk = screen_locked();
    if (lk < 0) return finish(3, "前提条件エラー: セッション情報が取れない (GUI セッション外で起動された)");
    if (lk > 0) return finish(3, "前提条件エラー: 画面がロック中");

    if (capture_denied()) return finish(3, "前提条件エラー: 画面収録の許可が無い");

    sleep((unsigned)wait_s);  /* 判定の定義上「N 秒後も生きているか」を見るので待つ */

    if (kill(pid, 0) != 0 && errno == ESRCH) return finish(10, "pid %d は %d 秒以内に終了した", pid, wait_s);

    int n = 0;
    CGRect bounds = CGRectZero;
    CGWindowID wid = find_window(pid, &n, &bounds);
    if (!wid) return finish(11, "pid %d のレイヤ 0 のウィンドウが無い", pid);

    CGImageRef img = CGWindowListCreateImage(CGRectNull, kCGWindowListOptionIncludingWindow, wid,
                                             kCGWindowImageBoundsIgnoreFraming);
    if (!img) return finish(13, "ウィンドウ %u を撮影できない", wid);
    size_t w, h;
    /* 画像の画素数 / ウィンドウの点の数 = 画面の倍率 (Retina なら 2) */
    size_t scale = bounds.size.width >= 1 ? (size_t)(CGImageGetWidth(img) / bounds.size.width + 0.5) : 1;
    int uni = is_uniform(img, scale ? scale : 1, &w, &h);
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)png, strlen(png), false);
    CGImageDestinationRef d = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
    if (d) { CGImageDestinationAddImage(d, img, NULL); CGImageDestinationFinalize(d); CFRelease(d); }
    CFRelease(url); CGImageRelease(img);
    if (uni) return finish(12, "ウィンドウ %u (%zux%zu) の中身が単色", wid, w, h);
    return finish(0, "PASS: pid %d のウィンドウ %u (%zux%zu、%d 枚) に中身がある", pid, wid, w, h, n);
}
