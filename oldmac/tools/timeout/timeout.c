/* timeout: OS X 10.11 に無い timeout(1) の最小実装 (GNU coreutils の主な動作に合わせる)
 *
 *   timeout [-s 信号] [-k 猶予秒] 秒 コマンド [引数...]
 *
 * - 秒は小数可 (0 は時間制限なし)。時間切れで子に信号 (既定 TERM) を送る
 * - -k: 信号を送ってもなお終わらなければ、その秒数後に KILL を送る
 * - 終了コード: 時間切れ 124 / timeout 自身の誤り 125 / 実行できない 126 / 見つからない 127 /
 *   それ以外は子の終了コード (信号で終わった子は 128+信号番号)
 * - 子は新しいプロセスグループで動かし、信号はグループ全体に送る (孫も止める)
 */
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>

static volatile sig_atomic_t timed_out = 0;
static pid_t child = 0;
static int term_sig = SIGTERM;
static double kill_after = 0;

static void set_alarm (double sec)
{
  struct itimerval it = { { 0, 0 }, { (time_t) sec, (suseconds_t) ((sec - (time_t) sec) * 1e6) } };
  if (it.it_value.tv_sec == 0 && it.it_value.tv_usec == 0)
    it.it_value.tv_usec = 1;
  setitimer (ITIMER_REAL, &it, NULL);
}

static void on_alarm (int sig)
{
  (void) sig;
  if (!timed_out)
    {
      timed_out = 1;
      kill (-child, term_sig);
      kill (child, term_sig);
      if (kill_after > 0)
        set_alarm (kill_after);
    }
  else
    {
      kill (-child, SIGKILL);
      kill (child, SIGKILL);
    }
}

static void on_forward (int sig)
{
  if (child > 0)
    {
      kill (-child, sig);
      kill (child, sig);
    }
}

static int parse_sig (const char *s)
{
  static const struct { const char *n; int v; } t[] = {
    { "HUP", SIGHUP }, { "INT", SIGINT }, { "QUIT", SIGQUIT }, { "KILL", SIGKILL },
    { "USR1", SIGUSR1 }, { "USR2", SIGUSR2 }, { "ALRM", SIGALRM }, { "TERM", SIGTERM } };
  char *end;
  long v = strtol (s, &end, 10);
  if (*s && !*end && v > 0 && v < NSIG)
    return (int) v;
  if (!strncasecmp (s, "SIG", 3))
    s += 3;
  for (size_t i = 0; i < sizeof t / sizeof t[0]; i++)
    if (!strcasecmp (s, t[i].n))
      return t[i].v;
  return -1;
}

static int parse_dur (const char *s, double *out)
{
  char *end;
  errno = 0;
  double v = strtod (s, &end);
  if (errno || end == s || v < 0)
    return -1;
  if (*end == 's' || *end == 0) ;
  else if (*end == 'm') v *= 60;
  else if (*end == 'h') v *= 3600;
  else if (*end == 'd') v *= 86400;
  else return -1;
  if (*end && end[1]) return -1;
  *out = v;
  return 0;
}

static int usage (void)
{
  fprintf (stderr, "使い方: timeout [-s 信号] [-k 猶予秒] 秒 コマンド [引数...]\n");
  return 125;
}

int main (int argc, char **argv)
{
  int opt;
  double dur;
  while ((opt = getopt (argc, argv, "+s:k:")) != -1)
    {
      if (opt == 's' && (term_sig = parse_sig (optarg)) > 0) continue;
      if (opt == 'k' && parse_dur (optarg, &kill_after) == 0) continue;
      return usage ();
    }
  if (argc - optind < 2 || parse_dur (argv[optind], &dur) != 0)
    return usage ();

  /* 子が新しいプロセスグループに入る前に信号が届いても取りこぼさないよう、先に受け口を用意する */
  struct sigaction sa;
  memset (&sa, 0, sizeof sa);
  sa.sa_handler = on_alarm;
  sigaction (SIGALRM, &sa, NULL);
  sa.sa_handler = on_forward;
  sigaction (SIGTERM, &sa, NULL);
  sigaction (SIGINT, &sa, NULL);
  sigaction (SIGHUP, &sa, NULL);

  child = fork ();
  if (child < 0)
    {
      perror ("timeout: fork");
      return 125;
    }
  if (child == 0)
    {
      setpgid (0, 0);
      signal (SIGTERM, SIG_DFL);
      signal (SIGINT, SIG_DFL);
      signal (SIGHUP, SIG_DFL);
      execvp (argv[optind + 1], &argv[optind + 1]);
      int e = errno;
      fprintf (stderr, "timeout: %s: %s\n", argv[optind + 1], strerror (e));
      _exit (e == ENOENT ? 127 : 126);
    }
  setpgid (child, child);
  if (dur > 0)
    set_alarm (dur);

  int status;
  while (waitpid (child, &status, 0) < 0)
    if (errno != EINTR)
      {
        perror ("timeout: waitpid");
        return 125;
      }
  if (timed_out)
    return 124;
  if (WIFSIGNALED (status))
    return 128 + WTERMSIG (status);
  return WEXITSTATUS (status);
}
