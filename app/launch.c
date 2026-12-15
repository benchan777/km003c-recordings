#include <limits.h>
#include <mach-o/dyld.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int main(void) {
    char exec_path[PATH_MAX], resolved[PATH_MAX], ui[PATH_MAX], helper[PATH_MAX];
    uint32_t size = sizeof(exec_path);
    if (_NSGetExecutablePath(exec_path, &size) || !realpath(exec_path, resolved)) return 1;
    char *end = strrchr(resolved, '/');
    if (!end) return 1;
    *end = 0;
    if (snprintf(ui, sizeof(ui), "%s/../Resources/Native.js", resolved) >= sizeof(ui) ||
        snprintf(helper, sizeof(helper), "%s/offline-log", resolved) >= sizeof(helper)) return 1;
    execl("/usr/bin/osascript", "osascript", "-l", "JavaScript", ui, helper, (char *)NULL);
    perror("Could not start KM003C Offline Recordings");
    return 1;
}
