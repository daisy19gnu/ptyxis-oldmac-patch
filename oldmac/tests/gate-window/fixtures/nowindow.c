/* ウィンドウを出さずに 60 秒生きる → gate は rc=11 になるはず */
#include <unistd.h>
int main(void) { sleep(60); return 0; }
