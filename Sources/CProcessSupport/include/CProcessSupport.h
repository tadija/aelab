#ifndef AELAB_PROCESS_SUPPORT_H
#define AELAB_PROCESS_SUPPORT_H
#include <sys/types.h>
// Return a POSIX error number, or zero with the child PID on success.
int aelab_spawn(const char *executable, char *const argv[], char *const envp[],
                int input_fd, int output_fd, int error_fd, pid_t *child);
// Return waitpid's result and decode a reaped child's exit status.
pid_t aelab_wait(pid_t child, int blocking, int *status);
#endif
