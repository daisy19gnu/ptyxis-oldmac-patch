/* oldmac_compat.h: OS X 10.11 に無い (10.12 で入った) OS の関数を、自前の関数へ付け替える。
 *
 * BlinkGTK-OldMac (旧 BlinkGTK-Intel-Mac)、2026-12-14 版 (v2)。
 * 目標: 1 つの Chromium を 10.11 でも macOS 13 以上でも動かす。
 *
 * 使い方: 動作下限が 10.12 未満のとき、mac 向けの C / C++ / Objective-C のすべての翻訳単位に
 * `-include` で読み込ませる (//build/config/mac:runtime_library)。実体は oldmac_compat.c。
 *
 * 仕組み:
 *  1. 先に SDK のヘッダ (time.h・sys/random.h・mach/mach_time.h・os/lock.h) を読み込む。
 *  2. そのあとで、関数名・型名・CLOCK_* をマクロで oldmac_ の付いた名前へ付け替える。
 *     付け替えた先の宣言には可用性の属性 (API_AVAILABLE(macos(10.12))) が無いので、
 *     -Wunguarded-availability のエラーにならない。ほかの API の検査はそのまま残る。
 *  3. oldmac_compat.c は OS の本物を weak 参照し、あればそれを呼ぶ (10.12 以降)。無いときだけ代わりの実装を使う。
 *     dlsym は使わない (メモリ割り当てのロックの中から呼ばれるため。dlsym の中でまた malloc が呼ばれるおそれ)。
 *
 * 付け替える一覧は、洗い出しビルド (2026-12-13、out/Mac_x64_Legacy) の -Wunguarded-availability のエラーから決めた。
 * 推測で足さない。新しく出たら、そのエラーを根拠に足す。
 *
 * 注意: Rust の標準ライブラリなど、このヘッダを通らないコードが呼ぶ OS の関数は付け替わらない。
 * それはリンク後に scripts/oldos/check-oldos-symbols.py で見つける。
 */
#ifndef OLDMAC_COMPAT_H_
#define OLDMAC_COMPAT_H_

#if defined(__APPLE__) && !defined(__ASSEMBLER__)

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <sys/random.h>
#include <time.h>
#include <mach/mach_time.h>
#include <os/lock.h>

#ifdef __cplusplus
extern "C" {
#endif

#define OLDMAC_COMPAT_HIDDEN __attribute__((visibility("hidden")))

/* os_unfair_lock と同じ大きさ・同じ初期値 (0)。SDK の型は可用性の属性付きなので使わない。 */
typedef struct oldmac_unfair_lock_s {
  uint32_t _oldmac_opaque;
} oldmac_unfair_lock;

OLDMAC_COMPAT_HIDDEN int oldmac_clock_gettime(clockid_t clock_id, struct timespec* tp);
OLDMAC_COMPAT_HIDDEN uint64_t oldmac_clock_gettime_nsec_np(clockid_t clock_id);
OLDMAC_COMPAT_HIDDEN uint64_t oldmac_mach_continuous_time(void);
OLDMAC_COMPAT_HIDDEN int oldmac_getentropy(void* buffer, size_t size);
OLDMAC_COMPAT_HIDDEN void oldmac_os_unfair_lock_lock(oldmac_unfair_lock* lock);
OLDMAC_COMPAT_HIDDEN void oldmac_os_unfair_lock_lock_with_options(oldmac_unfair_lock* lock,
                                                                  uint32_t options);
OLDMAC_COMPAT_HIDDEN bool oldmac_os_unfair_lock_trylock(oldmac_unfair_lock* lock);
OLDMAC_COMPAT_HIDDEN void oldmac_os_unfair_lock_unlock(oldmac_unfair_lock* lock);

#ifdef __cplusplus
}  /* extern "C" */
#endif

/* 実体 (oldmac_compat.c) と検査は、OS の本物の名前を使うので付け替えない。 */
#if !defined(OLDMAC_COMPAT_IMPLEMENTATION)

#define clock_gettime oldmac_clock_gettime
#define clock_gettime_nsec_np oldmac_clock_gettime_nsec_np
#define mach_continuous_time oldmac_mach_continuous_time
#define getentropy oldmac_getentropy

#define os_unfair_lock oldmac_unfair_lock
#define os_unfair_lock_lock oldmac_os_unfair_lock_lock
#define os_unfair_lock_lock_with_options oldmac_os_unfair_lock_lock_with_options
#define os_unfair_lock_trylock oldmac_os_unfair_lock_trylock
#define os_unfair_lock_unlock oldmac_os_unfair_lock_unlock

#undef OS_UNFAIR_LOCK_INIT
#if defined(__cplusplus) && __cplusplus >= 201103L
#define OS_UNFAIR_LOCK_INIT (oldmac_unfair_lock{})
#elif defined(__cplusplus)
#define OS_UNFAIR_LOCK_INIT (oldmac_unfair_lock())
#else
#define OS_UNFAIR_LOCK_INIT ((oldmac_unfair_lock){0})
#endif

/* SDK の CLOCK_* は可用性の属性付きの列挙子 (_CLOCK_*) を指す。値は SDK 15.5 usr/include/_time.h:157-173 と同じ。 */
#undef CLOCK_REALTIME
#undef CLOCK_MONOTONIC
#undef CLOCK_MONOTONIC_RAW
#undef CLOCK_MONOTONIC_RAW_APPROX
#undef CLOCK_UPTIME_RAW
#undef CLOCK_UPTIME_RAW_APPROX
#undef CLOCK_PROCESS_CPUTIME_ID
#undef CLOCK_THREAD_CPUTIME_ID
#define CLOCK_REALTIME ((clockid_t)0)
#define CLOCK_MONOTONIC_RAW ((clockid_t)4)
#define CLOCK_MONOTONIC_RAW_APPROX ((clockid_t)5)
#define CLOCK_MONOTONIC ((clockid_t)6)
#define CLOCK_UPTIME_RAW ((clockid_t)8)
#define CLOCK_UPTIME_RAW_APPROX ((clockid_t)9)
#define CLOCK_PROCESS_CPUTIME_ID ((clockid_t)12)
#define CLOCK_THREAD_CPUTIME_ID ((clockid_t)16)

#endif  /* !OLDMAC_COMPAT_IMPLEMENTATION */

#endif  /* __APPLE__ && !__ASSEMBLER__ */

#endif  /* OLDMAC_COMPAT_H_ */
