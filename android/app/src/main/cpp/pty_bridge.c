#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <jni.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

static char *dup_jstring(JNIEnv *env, jstring jstr) {
    if (!jstr) return NULL;
    const char *utf = (*env)->GetStringUTFChars(env, jstr, NULL);
    if (!utf) return NULL;
    char *copy = strdup(utf);
    (*env)->ReleaseStringUTFChars(env, jstr, utf);
    return copy;
}

static char **dup_jstring_array(JNIEnv *env, jobjectArray arr) {
    jsize len = arr ? (*env)->GetArrayLength(env, arr) : 0;
    char **out = calloc((size_t)len + 1, sizeof(char *));
    if (!out) return NULL;
    for (jsize i = 0; i < len; i++) {
        jstring item = (jstring)(*env)->GetObjectArrayElement(env, arr, i);
        out[i] = item ? dup_jstring(env, item) : strdup("");
        if (item) (*env)->DeleteLocalRef(env, item);
        if (!out[i]) {
            for (jsize j = 0; j < i; j++) free(out[j]);
            free(out);
            return NULL;
        }
    }
    out[len] = NULL;
    return out;
}

static void free_c_array(char **arr) {
    if (!arr) return;
    for (size_t i = 0; arr[i] != NULL; i++) {
        free(arr[i]);
    }
    free(arr);
}

JNIEXPORT jintArray JNICALL
Java_com_velocelab_go_PtyNative_spawnPty(
        JNIEnv *env,
        jclass clazz,
        jstring jcmd,
        jobjectArray jargs,
        jobjectArray jenv,
        jstring jcwd,
        jint rows,
        jint cols) {
    (void)clazz;

    char *cmd = dup_jstring(env, jcmd);
    char *cwd = dup_jstring(env, jcwd);
    char **argv = dup_jstring_array(env, jargs);
    char **envp = dup_jstring_array(env, jenv);

    if (!cmd || !argv || !envp) {
        free(cmd);
        free(cwd);
        free_c_array(argv);
        free_c_array(envp);
        return NULL;
    }

    int master = open("/dev/ptmx", O_RDWR | O_CLOEXEC);
    if (master < 0) {
        free(cmd);
        free(cwd);
        free_c_array(argv);
        free_c_array(envp);
        return NULL;
    }

    char slave_path[128];
    if (grantpt(master) != 0 ||
        unlockpt(master) != 0 ||
        ptsname_r(master, slave_path, sizeof(slave_path)) != 0) {
        close(master);
        free(cmd);
        free(cwd);
        free_c_array(argv);
        free_c_array(envp);
        return NULL;
    }

    struct winsize ws;
    memset(&ws, 0, sizeof(ws));
    ws.ws_row = rows > 0 ? (unsigned short)rows : 24;
    ws.ws_col = cols > 0 ? (unsigned short)cols : 80;
    ioctl(master, TIOCSWINSZ, &ws);

    pid_t pid = fork();
    if (pid == 0) {
        close(master);

        sigset_t empty_mask;
        sigemptyset(&empty_mask);
        sigprocmask(SIG_SETMASK, &empty_mask, NULL);

        struct sigaction sa;
        memset(&sa, 0, sizeof(sa));
        sa.sa_handler = SIG_DFL;
        sigaction(SIGHUP, &sa, NULL);
        sigaction(SIGINT, &sa, NULL);
        sigaction(SIGQUIT, &sa, NULL);
        sigaction(SIGPIPE, &sa, NULL);
        sigaction(SIGTERM, &sa, NULL);
        sigaction(SIGCHLD, &sa, NULL);

        setsid();

        int slave = open(slave_path, O_RDWR);
        if (slave < 0) {
            _exit(126);
        }
        ioctl(slave, TIOCSCTTY, 0);

        dup2(slave, STDIN_FILENO);
        dup2(slave, STDOUT_FILENO);
        dup2(slave, STDERR_FILENO);
        if (slave > STDERR_FILENO) {
            close(slave);
        }

        for (int fd = 3; fd < 1024; fd++) {
            close(fd);
        }

        if (cwd && cwd[0]) {
            (void)chdir(cwd);
        }

        execve(cmd, argv, envp);
        _exit(127);
    }

    free(cmd);
    free(cwd);
    free_c_array(argv);
    free_c_array(envp);

    if (pid < 0) {
        close(master);
        return NULL;
    }

    jintArray result = (*env)->NewIntArray(env, 2);
    if (!result) {
        close(master);
        kill(pid, SIGKILL);
        return NULL;
    }
    jint pair[2] = {(jint)master, (jint)pid};
    (*env)->SetIntArrayRegion(env, result, 0, 2, pair);
    return result;
}

JNIEXPORT jint JNICALL
Java_com_velocelab_go_PtyNative_resizePty(
        JNIEnv *env, jclass clazz, jint master_fd, jint rows, jint cols) {
    (void)env;
    (void)clazz;
    if (master_fd < 0) return -EINVAL;
    struct winsize ws;
    memset(&ws, 0, sizeof(ws));
    ws.ws_row = rows > 0 ? (unsigned short)rows : 24;
    ws.ws_col = cols > 0 ? (unsigned short)cols : 80;
    if (ioctl((int)master_fd, TIOCSWINSZ, &ws) != 0) {
        return -errno;
    }
    return 0;
}

JNIEXPORT jint JNICALL
Java_com_velocelab_go_PtyNative_writePty(
        JNIEnv *env, jclass clazz, jint master_fd, jbyteArray data) {
    (void)clazz;
    if (master_fd < 0 || !data) return -EINVAL;
    jsize len = (*env)->GetArrayLength(env, data);
    if (len <= 0) return 0;

    jbyte *bytes = (*env)->GetByteArrayElements(env, data, NULL);
    if (!bytes) return -ENOMEM;

    jsize written = 0;
    while (written < len) {
        ssize_t n = write((int)master_fd, bytes + written, (size_t)(len - written));
        if (n < 0) {
            if (errno == EINTR) continue;
            int err = errno;
            (*env)->ReleaseByteArrayElements(env, data, bytes, JNI_ABORT);
            return -err;
        }
        written += (jsize)n;
    }
    (*env)->ReleaseByteArrayElements(env, data, bytes, JNI_ABORT);
    return written;
}

JNIEXPORT jint JNICALL
Java_com_velocelab_go_PtyNative_readPty(
        JNIEnv *env, jclass clazz, jint master_fd, jbyteArray buffer) {
    (void)clazz;
    if (master_fd < 0 || !buffer) return -1;
    jsize buf_len = (*env)->GetArrayLength(env, buffer);
    if (buf_len <= 0) return 0;

    unsigned char tmp[8192];
    size_t to_read = (size_t)buf_len < sizeof(tmp) ? (size_t)buf_len : sizeof(tmp);
    ssize_t n;
    do {
        n = read((int)master_fd, tmp, to_read);
    } while (n < 0 && errno == EINTR);

    if (n <= 0) {
        return -1;
    }
    (*env)->SetByteArrayRegion(env, buffer, 0, (jsize)n, (const jbyte *)tmp);
    return (jint)n;
}

JNIEXPORT void JNICALL
Java_com_velocelab_go_PtyNative_closeFd(
        JNIEnv *env, jclass clazz, jint fd) {
    (void)env;
    (void)clazz;
    if (fd >= 0) {
        close((int)fd);
    }
}

JNIEXPORT void JNICALL
Java_com_velocelab_go_PtyNative_killProcessGroup(
        JNIEnv *env, jclass clazz, jint pid, jint sig) {
    (void)env;
    (void)clazz;
    if (pid > 1 && pid != getpid()) {
        kill(-pid, (int)sig);
        kill(pid, (int)sig);
    }
}

JNIEXPORT jint JNICALL
Java_com_velocelab_go_PtyNative_waitPid(
        JNIEnv *env, jclass clazz, jint pid) {
    (void)env;
    (void)clazz;
    if (pid <= 0) return -1;
    int status = 0;
    pid_t r;
    do {
        r = waitpid((pid_t)pid, &status, 0);
    } while (r < 0 && errno == EINTR);
    if (r < 0) return -1;
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return -1;
}
