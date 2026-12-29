// End the managed listener if the GUI crashes or is force-quit.
// Standalone engine use is unchanged when the opt-in variable is absent.
#include <sys/event.h>
#include <pthread.h>
#include <errno.h>
#include <stdlib.h>
#include <unistd.h>

static int queue;

static void *wait_for_parent(void *unused) {
    (void)unused;
    struct kevent event;
    int status;
    do {
        status = kevent(queue, NULL, 0, &event, 1, NULL);
    } while (status == -1 && errno == EINTR);
    _exit(status == 1 ? EXIT_SUCCESS : EXIT_FAILURE);
}

__attribute__((constructor))
static void watch_parent(void) {
    const char *value = getenv("KIYI_PARENT_PID");
    if (!value) return;
    char *end;
    long pid = strtol(value, &end, 10);
    if (*end || pid <= 1 || pid != getppid()) _exit(EXIT_FAILURE);
    queue = kqueue();
    if (queue == -1) _exit(EXIT_FAILURE);
    struct kevent change;
    EV_SET(&change, pid, EVFILT_PROC, EV_ADD | EV_ONESHOT, NOTE_EXIT, 0, NULL);
    if (kevent(queue, &change, 1, NULL, 0, NULL) == -1 || pid != getppid())
        _exit(EXIT_FAILURE);
    pthread_t thread;
    if (pthread_create(&thread, NULL, wait_for_parent, NULL)) _exit(EXIT_FAILURE);
    pthread_detach(thread);
}
