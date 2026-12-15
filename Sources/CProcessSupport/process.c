#ifndef __APPLE__
#define _GNU_SOURCE
#endif
#include "CProcessSupport.h"
#include <errno.h>
#include <signal.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>

int aelab_spawn(const char *executable, char *const argv[], char *const envp[],
                int input_fd, int output_fd, int error_fd, pid_t *child) {
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attributes;
    int error = posix_spawn_file_actions_init(&actions);
    if (error) return error;
    error = posix_spawnattr_init(&attributes);
    if (error) { posix_spawn_file_actions_destroy(&actions); return error; }
    sigset_t mask, defaults;
    sigemptyset(&mask);
    sigemptyset(&defaults);
    int signals[] = {SIGINT, SIGQUIT, SIGTERM, SIGHUP, SIGPIPE, SIGCHLD};
    for (unsigned i = 0; i < sizeof(signals) / sizeof(signals[0]); i++)
        sigaddset(&defaults, signals[i]);
    short flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF;
#ifdef __APPLE__
    flags |= POSIX_SPAWN_CLOEXEC_DEFAULT;
#endif
    if (!(error = posix_spawn_file_actions_adddup2(&actions, input_fd, STDIN_FILENO)) &&
        !(error = posix_spawn_file_actions_adddup2(&actions, output_fd, STDOUT_FILENO)) &&
        !(error = posix_spawn_file_actions_adddup2(&actions, error_fd, STDERR_FILENO)) &&
#ifndef __APPLE__
        !(error = posix_spawn_file_actions_addclosefrom_np(&actions, STDERR_FILENO + 1)) &&
#endif
        !(error = posix_spawnattr_setsigmask(&attributes, &mask)) &&
        !(error = posix_spawnattr_setsigdefault(&attributes, &defaults)) &&
        !(error = posix_spawnattr_setflags(&attributes, flags)) &&
        !(error = posix_spawnattr_setpgroup(&attributes, 0))) {
        error = posix_spawn(child, executable, &actions, &attributes, argv, envp);
    }
    posix_spawnattr_destroy(&attributes);
    posix_spawn_file_actions_destroy(&actions);
    return error;
}

pid_t aelab_wait(pid_t child, int blocking, int *status) {
    int raw;
    pid_t result;
    do { result = waitpid(child, &raw, blocking ? 0 : WNOHANG); }
    while (result < 0 && errno == EINTR);
    if (result == child) *status = WIFEXITED(raw) ? WEXITSTATUS(raw) : WTERMSIG(raw);
    return result;
}
