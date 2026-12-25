/* window-png <出力 PNG> <倍率> <種類>: 判定に渡す 400x200 点のウィンドウの画像を作る。
 * ボタンの位置は macOS 15.8.3 の Ptyxis で測ったもの (上端から 14〜25 行目、2026-12-24)。
 *   buttons 透明な中身と 3 色のボタン / grey 同じく灰色のボタン (前面でないとき) / empty ボタンも無い
 *   line ボタンと、ヘッダーバーの下の横線 1 本だけ (macOS 10.13.6 の Ptyxis で中身が描かれないとき、2026-12-25)
 *   low 同じ横線が、ヘッダーバーより下にある (中身) / thick 太い横線 (中身)
 *   mark ボタンのすぐ右下に小さな中身がある / two 丸が 2 つだけ (ボタンではない) */
#include <ApplicationServices/ApplicationServices.h>
#include <ImageIO/ImageIO.h>
#include <string.h>
int main(int argc, char **argv) {
    if (argc != 4) return 64;
    int s = atoi(argv[2]);
    const char *kind = argv[3];
    size_t w = 400 * s, h = 200 * s;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast);
    CGContextScaleCTM(c, s, s);
    static const CGFloat rgb[3][3] = {{1, .3, .3}, {1, .75, 0}, {0, .8, .2}};
    int n = !strcmp(kind, "empty") ? 0 : !strcmp(kind, "two") ? 2 : 3;
    for (int i = 0; i < n; i++) {
        if (!strcmp(kind, "grey")) CGContextSetRGBFillColor(c, .8, .8, .8, 1);
        else CGContextSetRGBFillColor(c, rgb[i][0], rgb[i][1], rgb[i][2], 1);
        CGContextFillEllipseInRect(c, CGRectMake(13 + 20 * i, 200 - 26, 12, 12));
    }
    int line = !strcmp(kind, "line"), low = !strcmp(kind, "low"), thick = !strcmp(kind, "thick");
    if (line || low || thick) {
        CGFloat t = thick ? 4 : 1;
        CGContextSetRGBFillColor(c, .855, .855, .855, 1);
        CGContextFillRect(c, CGRectMake(0, 200 - (low ? 100 : 37) - t, 400, t));
    }
    if (!strcmp(kind, "mark")) {
        CGContextSetRGBFillColor(c, .2, .2, .2, 1);
        CGContextFillRect(c, CGRectMake(68, 200 - 36, 8, 5));
    }
    CGImageRef img = CGBitmapContextCreateImage(c);
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)argv[1], strlen(argv[1]), false);
    CGImageDestinationRef d = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
    if (!d) return 1;
    CGImageDestinationAddImage(d, img, NULL);
    return CGImageDestinationFinalize(d) ? 0 : 1;
}
