/* oldmac_compat.c: oldmac_compat.h が付け替えた関数の実体。
 *
 * BlinkGTK-OldMac (旧 BlinkGTK-Intel-Mac)、2026-12-14 版 (v2)。v1 (2026-12-13、同じ名前で定義して
 * dlsym で本物を探す方式) は attic/ にある。v2 で変えた点:
 *  - 自前の関数は oldmac_ の付いた名前にし、呼び出し側はヘッダのマクロで付け替える。
 *  - OS の本物は weak 参照にする。10.11 では dyld が NULL を入れる。dlsym は使わない
 *    (partition_alloc のロックの中から呼ばれるので、dlsym の中で malloc が呼ばれると戻ってこなくなるおそれ)。
 *  - 対象は洗い出しビルド (2026-12-13) でエラーになった関数だけ。v1 にあった os_log・pthread_cpu_number_np・
 *    SecTaskGetCodeSignStatus・clock_getres・mach_continuous_approximate_time・os_unfair_lock_assert_* は、
 *    エラーに出なかったので外した (出たら足す)。
 *
 * どちらの実装を使うかは、weak 参照が NULL かどうかで決まる。プロセスの中では変わらない
 * (ロックのように、同じ対象を 2 通りの実装で扱うと壊れるものがあるため)。
 *
 * 代わりの実装の限界は関数ごとに書く。読む人が「10.11 で何が変わるか」を知れるように。
 */
/* Chromium の unsafe-buffer 検査: getentropy の代わりの実装の read ループでポインタを進める (長さは呼び出し側の len で抑える)。 */
#ifdef UNSAFE_BUFFERS_BUILD
#pragma allow_unsafe_buffers
#endif

/* Chromium では oldmac_compat.h が -include で先に読み込まれるので、BUILD.gn の defines でも
 * OLDMAC_COMPAT_IMPLEMENTATION を渡す (付け替えのマクロをこのファイルで有効にしないため)。 */
#ifndef OLDMAC_COMPAT_IMPLEMENTATION
#define OLDMAC_COMPAT_IMPLEMENTATION 1
#endif
#include "oldmac_compat.h"
#if defined(clock_gettime) || defined(os_unfair_lock) || defined(getentropy)
#error "oldmac_compat.c に付け替えのマクロが効いている (OLDMAC_COMPAT_IMPLEMENTATION を defines で渡す)"
#endif

#include <errno.h>
#include <fcntl.h>
#include <libkern/OSAtomic.h>
#include <mach/mach.h>
#include <sys/resource.h>
#include <sys/time.h>
#include <unistd.h>

/* このファイルは、可用性の検査の代わりに NULL の検査で本物の有無を見る。 */
#pragma clang diagnostic ignored "-Wunguarded-availability"
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Wdeprecated-declarations" /* OSSpinLock は 10.12 で非推奨 */

/* OS の本物。下限 10.11 では 10.12 の関数は weak 参照になる (明示もしておく)。 */
extern __uint64_t clock_gettime_nsec_np(clockid_t) __attribute__((weak_import));
extern uint64_t mach_continuous_time(void) __attribute__((weak_import));
extern int getentropy(void*, size_t) __attribute__((weak_import));
extern void os_unfair_lock_lock(os_unfair_lock_t) __attribute__((weak_import));
extern bool os_unfair_lock_trylock(os_unfair_lock_t) __attribute__((weak_import));
extern void os_unfair_lock_unlock(os_unfair_lock_t) __attribute__((weak_import));
/* 公開のヘッダには無い (partition_alloc の spinning_mutex.cc も自分で宣言している)。 */
extern void os_unfair_lock_lock_with_options(os_unfair_lock_t, uint32_t) __attribute__((weak_import));

_Static_assert(sizeof(oldmac_unfair_lock) == sizeof(os_unfair_lock), "os_unfair_lock と同じ大きさ");
_Static_assert(sizeof(oldmac_unfair_lock) == sizeof(OSSpinLock), "OSSpinLock と同じ大きさ");

/* ------------------------------------------------------------------ 時刻 */
static uint64_t abs_to_ns(uint64_t t) {
  static mach_timebase_info_data_t tb; /* 0 で始まり、1 回だけ埋める (同じ値を書くので競合しても害は無い) */
  if (tb.denom == 0) mach_timebase_info(&tb);
  return (uint64_t)((__uint128_t)t * tb.numer / tb.denom);
}

/* mach_continuous_time (10.12): スリープ中も進むカウンタ。
 * 代わり: mach_absolute_time。**スリープ中は進まない** (10.11 で、スリープをまたぐ時間差が短く見える)。 */
uint64_t oldmac_mach_continuous_time(void) {
  if (mach_continuous_time) return mach_continuous_time();
  return mach_absolute_time();
}

/* clockid_t の値は SDK 15.5 usr/include/_time.h:157-173 と同じ。 */
static int fallback_clock_ns(int clock_id, uint64_t* ns) {
  switch (clock_id) {
    case 0: /* CLOCK_REALTIME */ {
      struct timeval tv;
      if (gettimeofday(&tv, NULL) != 0) return -1;
      *ns = (uint64_t)tv.tv_sec * 1000000000ull + (uint64_t)tv.tv_usec * 1000ull; /* 精度はマイクロ秒 */
      return 0;
    }
    case 4: /* CLOCK_MONOTONIC_RAW */
    case 5: /* CLOCK_MONOTONIC_RAW_APPROX */
    case 6: /* CLOCK_MONOTONIC */
      /* 本物はスリープ中も進む。代わりはスリープ中に進まない (mach_continuous_time と同じ限界) */
    case 8: /* CLOCK_UPTIME_RAW */
    case 9: /* CLOCK_UPTIME_RAW_APPROX */
      *ns = abs_to_ns(mach_absolute_time());
      return 0;
    case 12: /* CLOCK_PROCESS_CPUTIME_ID */ {
      struct rusage ru;
      if (getrusage(RUSAGE_SELF, &ru) != 0) return -1;
      *ns = ((uint64_t)ru.ru_utime.tv_sec + (uint64_t)ru.ru_stime.tv_sec) * 1000000000ull +
            ((uint64_t)ru.ru_utime.tv_usec + (uint64_t)ru.ru_stime.tv_usec) * 1000ull;
      return 0;
    }
    case 16: /* CLOCK_THREAD_CPUTIME_ID */ {
      thread_basic_info_data_t info;
      mach_msg_type_number_t count = THREAD_BASIC_INFO_COUNT;
      mach_port_t self = mach_thread_self();
      kern_return_t kr = thread_info(self, THREAD_BASIC_INFO, (thread_info_t)&info, &count);
      mach_port_deallocate(mach_task_self(), self);
      if (kr != KERN_SUCCESS) return -1;
      *ns = ((uint64_t)info.user_time.seconds + (uint64_t)info.system_time.seconds) * 1000000000ull +
            ((uint64_t)info.user_time.microseconds + (uint64_t)info.system_time.microseconds) * 1000ull;
      return 0;
    }
    default:
      errno = EINVAL;
      return -1;
  }
}

/* clock_gettime_nsec_np (10.12): 失敗時は 0 を返し errno を設定する (man clock_gettime)。 */
uint64_t oldmac_clock_gettime_nsec_np(clockid_t clock_id) {
  if (clock_gettime_nsec_np) return clock_gettime_nsec_np(clock_id);
  uint64_t ns;
  return fallback_clock_ns((int)clock_id, &ns) == 0 ? ns : 0;
}

/* clock_gettime (10.12)。
 * 2026-12-16: Rust の標準ライブラリ (std::time 等) は clock_gettime をヘッダを通さずに参照するので、
 * マクロの付け替えが届かず、10.11 で dyld が「シンボルが無い」で起動を止める (crashpad_handler の
 * リンク結果の検査で検出)。そこで clock_gettime という名前そのものをここで定義する。
 * 同じ Mach-O の中の参照は、libSystem より先にこの定義に結び付く。Chromium は既定で
 * -fvisibility=hidden なので、この定義は外へ公開されない。
 * 本物の clock_gettime はこの名前で参照できなくなる (自分自身に結び付く) ので、10.12 以降は
 * 同じ時計を返す clock_gettime_nsec_np (10.12、weak 参照) を使う。 */
int clock_gettime(clockid_t clock_id, struct timespec* tp) {
  uint64_t ns;
  if (!tp) {
    errno = EFAULT;
    return -1;
  }
  if (clock_gettime_nsec_np) {
    errno = 0;
    ns = clock_gettime_nsec_np(clock_id);
    if (ns == 0 && errno != 0) return -1;
  } else if (fallback_clock_ns((int)clock_id, &ns) != 0) {
    return -1;
  }
  tp->tv_sec = (time_t)(ns / 1000000000ull);
  tp->tv_nsec = (long)(ns % 1000000000ull);
  return 0;
}

int oldmac_clock_gettime(clockid_t clock_id, struct timespec* tp) {
  return clock_gettime(clock_id, tp);
}

/* ------------------------------------------------------------------ 乱数 */
/* getentropy (10.12): 256 バイトまで。超えたら EIO (man getentropy)。
 * 代わり: /dev/urandom (10.11 では Yarrow)。
 * 限界: サンドボックスの中で /dev/urandom を開けるかは未確認 (Chromium のレンダラなど)。開けなければ EIO。 */
int oldmac_getentropy(void* buf, size_t len) {
  if (getentropy) return getentropy(buf, len);
  if (len > 256) {
    errno = EIO;
    return -1;
  }
  int fd = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    errno = EIO;
    return -1;
  }
  size_t done = 0;
  while (done < len) {
    ssize_t r = read(fd, (char*)buf + done, len - done);
    if (r < 0 && errno == EINTR) continue;
    if (r <= 0) {
      close(fd);
      errno = EIO;
      return -1;
    }
    done += (size_t)r;
  }
  close(fd);
  return 0;
}

/* ------------------------------------------------------------------ ロック */
/* os_unfair_lock (10.12): 中身は uint32_t 1 つ、初期値 0 (SDK 15.5 os/lock.h の OS_UNFAIR_LOCK_INIT)。
 * 代わり: OSSpinLock (int32_t、初期値 0 = OS_SPINLOCK_INIT)。大きさと初期値が同じなので同じ場所をそのまま使える。
 * 限界: スピンロックなので、優先度の逆転が起きうる (10.12 で非推奨になった理由)。所有者の検査はしない。 */
void oldmac_os_unfair_lock_lock(oldmac_unfair_lock* lock) {
  if (os_unfair_lock_lock) {
    os_unfair_lock_lock((os_unfair_lock_t)lock);
    return;
  }
  OSSpinLockLock((OSSpinLock*)lock);
}

/* options (OS_UNFAIR_LOCK_DATA_SYNCHRONIZATION 等) は代わりの実装では無視する。 */
void oldmac_os_unfair_lock_lock_with_options(oldmac_unfair_lock* lock, uint32_t options) {
  if (os_unfair_lock_lock_with_options) {
    os_unfair_lock_lock_with_options((os_unfair_lock_t)lock, options);
    return;
  }
  if (os_unfair_lock_lock) { /* 念のため: with_options だけ無い OS */
    os_unfair_lock_lock((os_unfair_lock_t)lock);
    return;
  }
  OSSpinLockLock((OSSpinLock*)lock);
}

bool oldmac_os_unfair_lock_trylock(oldmac_unfair_lock* lock) {
  if (os_unfair_lock_trylock) return os_unfair_lock_trylock((os_unfair_lock_t)lock);
  return OSSpinLockTry((OSSpinLock*)lock);
}

void oldmac_os_unfair_lock_unlock(oldmac_unfair_lock* lock) {
  if (os_unfair_lock_unlock) {
    os_unfair_lock_unlock((os_unfair_lock_t)lock);
    return;
  }
  OSSpinLockUnlock((OSSpinLock*)lock);
}
