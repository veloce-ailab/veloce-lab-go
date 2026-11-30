package com.velocelab.go

import android.content.Context
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

object PtyNative {
    init {
        System.loadLibrary("veloce_pty")
    }

    external fun spawnPty(
        cmd: String,
        args: Array<String>,
        env: Array<String>,
        cwd: String,
        rows: Int,
        cols: Int
    ): IntArray?

    external fun resizePty(masterFd: Int, rows: Int, cols: Int): Int
    external fun writePty(masterFd: Int, data: ByteArray): Int
    external fun readPty(masterFd: Int, buffer: ByteArray): Int
    external fun closeFd(fd: Int)
    external fun killProcessGroup(pid: Int, sig: Int)
    external fun waitPid(pid: Int): Int
}

object PtySessionManager {
    interface PtyEventListener {
        fun onPtyEvent(payload: Map<String, Any?>)
    }

    private data class PtySession(
        val id: String,
        val masterFd: Int,
        val pid: Int,
        val fdClosed: AtomicBoolean = AtomicBoolean(false),
        @Volatile var exited: Boolean = false
    ) {
        fun closeFdOnce() {
            if (fdClosed.compareAndSet(false, true)) {
                PtyNative.closeFd(masterFd)
            }
        }
    }

    private val sessions = ConcurrentHashMap<String, PtySession>()
    private val listeners = CopyOnWriteArrayList<PtyEventListener>()
    private val executor = Executors.newCachedThreadPool()
    private val scheduler = Executors.newSingleThreadScheduledExecutor()

    fun addListener(listener: PtyEventListener) {
        listeners.addIfAbsent(listener)
    }

    fun removeListener(listener: PtyEventListener) {
        listeners.remove(listener)
    }

    private fun emit(payload: Map<String, Any?>) {
        for (l in listeners) {
            l.onPtyEvent(payload)
        }
    }

    fun createSession(
        context: Context,
        sessionId: String,
        workDir: String,
        bindSdcard: Boolean,
        useProotCompat: Boolean,
        rows: Int,
        cols: Int
    ) {
        closeSession(sessionId)

        val env = ProotEnvironment(context.applicationContext)
        if (!env.isRootfsInstalled()) {
            throw IllegalStateException("Linux rootfs 尚未安装，请先初始化容器环境")
        }
        val spec = env.buildPtyLaunchSpec(
            workDir = workDir,
            bindSdcard = bindSdcard,
            useProotCompat = useProotCompat
        )

        val result = PtyNative.spawnPty(
            spec.executable,
            spec.args.toTypedArray(),
            spec.env.toTypedArray(),
            spec.hostCwd,
            rows.coerceAtLeast(10),
            cols.coerceAtLeast(20)
        ) ?: throw IllegalStateException("创建 PTY 终端会话失败")

        val masterFd = result[0]
        val pid = result[1]
        val session = PtySession(id = sessionId, masterFd = masterFd, pid = pid)
        sessions[sessionId] = session

        executor.execute {
            val buf = ByteArray(8192)
            try {
                while (!session.fdClosed.get()) {
                    val n = PtyNative.readPty(masterFd, buf)
                    if (n <= 0) break
                    val chunk = buf.copyOf(n)
                    emit(
                        mapOf(
                            "type" to "data",
                            "sessionId" to sessionId,
                            "data" to chunk
                        )
                    )
                }
            } finally {
                session.closeFdOnce()
            }
        }

        executor.execute {
            val exitCode = PtyNative.waitPid(pid)
            session.exited = true
            sessions.remove(sessionId, session)
            session.closeFdOnce()
            emit(
                mapOf(
                    "type" to "exit",
                    "sessionId" to sessionId,
                    "exitCode" to exitCode
                )
            )
        }
    }

    fun write(sessionId: String, data: ByteArray) {
        val session = sessions[sessionId] ?: return
        if (session.fdClosed.get() || data.isEmpty()) return
        PtyNative.writePty(session.masterFd, data)
    }

    fun resize(sessionId: String, rows: Int, cols: Int) {
        val session = sessions[sessionId] ?: return
        if (session.fdClosed.get()) return
        PtyNative.resizePty(session.masterFd, rows.coerceAtLeast(5), cols.coerceAtLeast(10))
    }

    fun closeSession(sessionId: String) {
        val session = sessions.remove(sessionId) ?: return
        session.closeFdOnce()
        if (!session.exited && session.pid > 1) {
            PtyNative.killProcessGroup(session.pid, 1)  // SIGHUP
            PtyNative.killProcessGroup(session.pid, 15) // SIGTERM
            scheduler.schedule({
                if (!session.exited) {
                    PtyNative.killProcessGroup(session.pid, 9) // SIGKILL
                }
            }, 500, TimeUnit.MILLISECONDS)
        }
    }

    fun listActiveSessionIds(): List<String> = sessions.keys.toList()
}
