/* test_oldmac_compat.c: oldmac_compat (v2、2026-12-14) の検査。
 * 10.11 (代わりの実装) と 10.12 以降 (OS の本物へ転送) の両方で動かす。
 * 使い方: oldmac_compat/run-tests.sh <ssh の接続先>
 *
 * このファイルは Chromium の呼び出し側と同じく、`-include oldmac_compat.h` を付けて
 * **OS の名前のまま** (clock_gettime・os_unfair_lock など) 書く。マクロで付け替わることも検査の対象。
 * 出力: 関数ごとに path=real (OS の本物) / fallback (代わりの実装) と PASS/FAIL。最後に合計。終了コード 0 = 全部 PASS。
 */
#include <dlfcn.h>
#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/random.h>
#include <sys/time.h>
#include <time.h>
#include <mach/mach_time.h>
#include <os/lock.h>

#ifndef OLDMAC_COMPAT_H_
#error "-include oldmac_compat.h を付けてコンパイルする"
#endif

/* partition_alloc の spinning_mutex.cc:315-319 と同じ書き方 (自分で weak 宣言して NULL を見る) */
void __attribute__((weak)) os_unfair_lock_lock_with_options(os_unfair_lock* lock, uint32_t options);

static int fails, passes;
static void check(const char* name, int ok, const char* detail) {
  const char* path = dlsym(RTLD_DEFAULT, name) ? "real" : "fallback"; /* 文字列は付け替わらない */
  printf("%-4s %-34s path=%-8s %s\n", ok ? "PASS" : "FAIL", name, path, detail);
  if (ok) passes++; else fails++;
}

static os_unfair_lock g_lock = OS_UNFAIR_LOCK_INIT;
static long g_counter;
static void* worker(void* arg) {
  (void)arg;
  for (int i = 0; i < 200000; i++) {
    if (i & 1) os_unfair_lock_lock(&g_lock); else os_unfair_lock_lock_with_options(&g_lock, 0x10000);
    g_counter++;
    os_unfair_lock_unlock(&g_lock);
  }
  return NULL;
}

int main(void) {
  char d[200];
  /* 時刻 */
  uint64_t a = mach_continuous_time(), b = mach_continuous_time();
  check("mach_continuous_time", a > 0 && b >= a, "単調");

  struct timespec ts; struct timeval tv;
  gettimeofday(&tv, NULL);
  int r = clock_gettime(CLOCK_REALTIME, &ts);
  long diff = (long)ts.tv_sec - (long)tv.tv_sec;
  snprintf(d, sizeof d, "REALTIME rc=%d 差=%lds", r, diff);
  check("clock_gettime", r == 0 && diff >= 0 && diff <= 1 && ts.tv_nsec >= 0 && ts.tv_nsec < 1000000000, d);

  uint64_t u1 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
  struct timespec ts2; clock_gettime(CLOCK_UPTIME_RAW, &ts2);
  uint64_t u2 = (uint64_t)ts2.tv_sec * 1000000000ull + (uint64_t)ts2.tv_nsec;
  uint64_t m1 = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW_APPROX); /* base/time/time_apple.mm:184 */
  errno = 0;
  uint64_t bad = clock_gettime_nsec_np((clockid_t)9999);
  int bad_errno = errno;
  snprintf(d, sizeof d, "UPTIME_RAW 差=%lluns MONO_RAW_APPROX=%llu 不正 ID→%llu errno=%d",
           (unsigned long long)(u2 - u1), (unsigned long long)m1, (unsigned long long)bad, bad_errno);
  check("clock_gettime_nsec_np", u1 > 0 && u2 >= u1 && u2 - u1 < 100000000ull && m1 > 0 && bad == 0 && bad_errno == EINVAL, d);

  /* スレッドの CPU 時間が進む (base/time/time_apple.mm:104) */
  struct timespec c1, c2;
  clock_gettime(CLOCK_THREAD_CPUTIME_ID, &c1);
  volatile uint64_t x = 0; for (uint64_t i = 0; i < 50000000ull; i++) x += i;
  clock_gettime(CLOCK_THREAD_CPUTIME_ID, &c2);
  uint64_t n1 = (uint64_t)c1.tv_sec * 1000000000ull + (uint64_t)c1.tv_nsec;
  uint64_t n2 = (uint64_t)c2.tv_sec * 1000000000ull + (uint64_t)c2.tv_nsec;
  snprintf(d, sizeof d, "THREAD_CPUTIME %llu→%llu", (unsigned long long)n1, (unsigned long long)n2);
  check("clock_gettime(THREAD)", n2 > n1, d);

  /* 乱数 */
  unsigned char buf[256], buf2[256]; memset(buf, 0, sizeof buf); memset(buf2, 0, sizeof buf2);
  int e1 = getentropy(buf, 256), e2 = getentropy(buf2, 256);
  errno = 0; int e3 = getentropy(buf, 257); int ee3 = errno;
  snprintf(d, sizeof d, "256→%d 2 回の値が違う=%d 257→%d errno=%d", e1, memcmp(buf, buf2, 256) != 0, e3, ee3);
  check("getentropy", e1 == 0 && e2 == 0 && memcmp(buf, buf2, 256) != 0 && e3 == -1 && ee3 == EIO, d);

  /* ロック: 4 スレッド × 200000 回の加算が欠けない。保持中の trylock は失敗する */
  pthread_t th[4];
  for (int i = 0; i < 4; i++) pthread_create(&th[i], NULL, worker, NULL);
  for (int i = 0; i < 4; i++) pthread_join(th[i], NULL);
  os_unfair_lock_lock(&g_lock);
  bool t_held = os_unfair_lock_trylock(&g_lock);
  os_unfair_lock_unlock(&g_lock);
  bool t_free = os_unfair_lock_trylock(&g_lock);
  if (t_free) os_unfair_lock_unlock(&g_lock);
  snprintf(d, sizeof d, "合計=%ld (期待 800000) 保持中 trylock=%d 解放後=%d with_options の宣言=%s",
           g_counter, t_held, t_free, os_unfair_lock_lock_with_options ? "解決" : "NULL");
  check("os_unfair_lock_lock", g_counter == 800000 && !t_held && t_free && os_unfair_lock_lock_with_options, d);

  printf("合計: PASS %d / FAIL %d\n", passes, fails);
  return fails ? 1 : 0;
}
