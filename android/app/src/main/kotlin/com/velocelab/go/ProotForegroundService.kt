package com.velocelab.go

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.system.Os
import android.system.OsConstants
import androidx.core.app.NotificationCompat
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

object ProotRuntimeBus {
    interface LogListener {
        fun onLog(stream: String, line: String)
    }

    interface StateListener {
        fun onState(payload: Map<String, Any?>)
    }

    private val logListeners = CopyOnWriteArrayList<LogListener>()
    private val stateListeners = CopyOnWriteArrayList<StateListener>()

    @Volatile var isRunning: Boolean = false
    @Volatile var isTaskKeepAliveActive: Boolean = false
    @Volatile var currentPid: Long = -1L
    @Volatile var currentPort: Int = 3000
    @Volatile var currentMode: String = "dev"
    @Volatile var currentEngine: String = "tawcroot"
    @Volatile var startedAtMs: Long = 0L

    fun addLogListener(listener: LogListener) {
        logListeners.addIfAbsent(listener)
    }

    fun removeLogListener(listener: LogListener) {
        logListeners.remove(listener)
    }

    fun addStateListener(listener: StateListener) {
        stateListeners.addIfAbsent(listener)
    }

    fun removeStateListener(listener: StateListener) {
        stateListeners.remove(listener)
    }

    fun emitLog(stream: String, line: String) {
        for (l in logListeners) {
            l.onLog(stream, line)
        }
    }

    fun emitState(payload: Map<String, Any?>) {
        for (l in stateListeners) {
            l.onState(payload)
        }
    }

    fun uptimeMs(): Long {
        return if (isRunning && startedAtMs > 0L) {
            (System.currentTimeMillis() - startedAtMs).coerceAtLeast(0L)
        } else {
            0L
        }
    }
}

class ProotForegroundService : Service() {

    companion object {
        const val CHANNEL_ID = "veloce_lab_proot_keepalive_v2"
        const val NOTIFICATION_ID = 1001
        const val ACTION_START = "com.velocelab.go.ACTION_START"
        const val ACTION_STOP = "com.velocelab.go.ACTION_STOP"
        const val ACTION_TASK_START = "com.velocelab.go.ACTION_TASK_START"
        const val ACTION_TASK_UPDATE = "com.velocelab.go.ACTION_TASK_UPDATE"
        const val ACTION_TASK_STOP = "com.velocelab.go.ACTION_TASK_STOP"
        const val EXTRA_PORT = "port"
        const val EXTRA_MODE = "mode"
        const val EXTRA_BIND_SDCARD = "bind_sdcard"
        const val EXTRA_USE_PROOT_COMPAT = "use_proot_compat"
        const val EXTRA_TITLE = "title"
        const val EXTRA_CONTENT = "content"
    }

    private val executor = Executors.newCachedThreadPool()
    private val scheduler = Executors.newSingleThreadScheduledExecutor()
    private var notificationTicker: ScheduledFuture<*>? = null
    @Volatile private var serverProcess: Process? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    private fun startInForeground(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                ProotRuntimeBus.isTaskKeepAliveActive = false
                stopServerProcess()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }

            ACTION_TASK_START -> {
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "Veloce Lab Go · 后台任务"
                val content = intent.getStringExtra(EXTRA_CONTENT) ?: "正在执行 PRoot 环境任务..."
                ProotRuntimeBus.isTaskKeepAliveActive = true
                acquireLocks()
                startInForeground(buildNotification(title, content, showStopAction = ProotRuntimeBus.isRunning))
                return START_STICKY
            }

            ACTION_TASK_UPDATE -> {
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "Veloce Lab Go · 后台任务"
                val content = intent.getStringExtra(EXTRA_CONTENT) ?: "正在运行..."
                if (ProotRuntimeBus.isTaskKeepAliveActive || ProotRuntimeBus.isRunning) {
                    updateNotification(title, content, showStopAction = ProotRuntimeBus.isRunning)
                }
                return START_STICKY
            }

            ACTION_TASK_STOP -> {
                ProotRuntimeBus.isTaskKeepAliveActive = false
                if (!ProotRuntimeBus.isRunning) {
                    releaseLocks()
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf()
                } else {
                    updateRunningNotification()
                }
                return START_NOT_STICKY
            }

            ACTION_START, null -> {
                val port = intent?.getIntExtra(EXTRA_PORT, 3000) ?: 3000
                val mode = intent?.getStringExtra(EXTRA_MODE) ?: "dev"
                val bindSdcard = intent?.getBooleanExtra(EXTRA_BIND_SDCARD, false) ?: false
                val useProotCompat = intent?.getBooleanExtra(EXTRA_USE_PROOT_COMPAT, false) ?: false

                startInForeground(
                    buildNotification(
                        title = "Veloce Lab Go · 启动中",
                        content = "正在容器内启动服务端 (127.0.0.1:$port)...",
                        showStopAction = true
                    )
                )
                startServerProcess(port, mode, bindSdcard, useProotCompat)
                return START_STICKY
            }
        }
        return START_NOT_STICKY
    }

    private fun startServerProcess(
        port: Int,
        mode: String,
        bindSdcard: Boolean,
        useProotCompat: Boolean
    ) {
        if (ProotRuntimeBus.isRunning && serverProcess?.isAlive == true) {
            ProotRuntimeBus.emitLog("system", "Veloce Lab 服务已在运行 (PID: ${ProotRuntimeBus.currentPid})")
            updateRunningNotification()
            return
        }

        acquireLocks()

        executor.execute {
            val env = ProotEnvironment(applicationContext)
            try {
                val engine = env.resolveEngine(useProotCompat)
                val engineLabel = if (engine == "tawcroot") "tawcroot" else "PRoot (兼容模式)"
                ProotRuntimeBus.currentPort = port
                ProotRuntimeBus.currentMode = mode
                ProotRuntimeBus.currentEngine = engine
                ProotRuntimeBus.emitState(
                    mapOf(
                        "type" to "server",
                        "status" to "starting",
                        "port" to port,
                        "mode" to mode,
                        "engine" to engine,
                        "message" to "正在使用 $engineLabel 启动 Veloce Lab..."
                    )
                )

                val pb = env.buildProotProcessBuilder(
                    command = listOf("/usr/local/bin/veloce-start.sh", port.toString(), mode),
                    workDir = "/opt/veloce-lab",
                    bindSdcard = bindSdcard,
                    useProotCompat = useProotCompat
                )
                val process = pb.start()
                serverProcess = process

                val pid = extractPid(process)
                ProotRuntimeBus.isRunning = true
                ProotRuntimeBus.currentPid = pid
                ProotRuntimeBus.startedAtMs = System.currentTimeMillis()

                startNotificationTicker()
                updateRunningNotification()
                ProotRuntimeBus.emitLog("system", "容器服务进程已启动 (引擎: $engineLabel, PID: $pid, 端口: $port, 模式: $mode)")
                ProotRuntimeBus.emitState(
                    mapOf(
                        "type" to "server",
                        "status" to "running",
                        "running" to true,
                        "pid" to pid,
                        "port" to port,
                        "mode" to mode,
                        "engine" to engine,
                        "uptimeMs" to 0L
                    )
                )

                val stdoutFuture = executor.submit {
                    BufferedReader(InputStreamReader(process.inputStream, Charsets.UTF_8)).use { reader ->
                        var line: String? = reader.readLine()
                        while (line != null) {
                            ProotRuntimeBus.emitLog("stdout", line)
                            line = reader.readLine()
                        }
                    }
                }
                val stderrFuture = executor.submit {
                    BufferedReader(InputStreamReader(process.errorStream, Charsets.UTF_8)).use { reader ->
                        var line: String? = reader.readLine()
                        while (line != null) {
                            ProotRuntimeBus.emitLog("stderr", line)
                            line = reader.readLine()
                        }
                    }
                }

                val exitCode = process.waitFor()
                stdoutFuture.get()
                stderrFuture.get()

                ProotRuntimeBus.emitLog("system", "Veloce Lab 进程已退出 (exitCode=$exitCode)")
                cleanupState(if (exitCode == 0) "stopped" else "error", "进程已退出 (code=$exitCode)")
            } catch (e: Throwable) {
                ProotRuntimeBus.emitLog("stderr", "启动 PRoot 服务失败: ${e.message}")
                cleanupState("error", e.message ?: "Unknown error")
            } finally {
                stopNotificationTicker()
                if (!ProotRuntimeBus.isTaskKeepAliveActive) {
                    releaseLocks()
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf()
                }
            }
        }
    }

    private fun readProcessGroupId(statPath: String): Int? {
        return try {
            val content = File(statPath).readText()
            val rparen = content.lastIndexOf(')')
            if (rparen < 0 || rparen + 1 >= content.length) return null
            val parts = content.substring(rparen + 1).trim().split(Regex("\\s+"))
            // After "(comm)", index 0 is state, 1 is ppid, 2 is pgrp.
            parts.getOrNull(2)?.toIntOrNull()
        } catch (_: Throwable) {
            null
        }
    }

    private fun signalTawcrootProcessGroup(pid: Long, signal: Int) {
        if (pid <= 1L) return
        val p = pid.toInt()
        if (p == Os.getpid()) return
        val selfPgrp = readProcessGroupId("/proc/self/stat") ?: return
        if (selfPgrp == p) return
        try {
            Os.kill(-p, signal)
        } catch (_: Throwable) {
        }
    }

    private fun stopServerProcess() {
        stopNotificationTicker()
        val process = serverProcess
        serverProcess = null
        val pid = ProotRuntimeBus.currentPid
        val wasTawcroot = ProotRuntimeBus.currentEngine == "tawcroot"
        if (process != null) {
            ProotRuntimeBus.emitLog("system", "正在停止 Veloce Lab 服务...")
            if (wasTawcroot) {
                signalTawcrootProcessGroup(pid, OsConstants.SIGTERM)
            }
            try {
                process.destroy()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    if (!process.waitFor(3, TimeUnit.SECONDS)) {
                        if (wasTawcroot) {
                            signalTawcrootProcessGroup(pid, OsConstants.SIGKILL)
                        }
                        process.destroyForcibly()
                    }
                } else {
                    if (wasTawcroot) {
                        signalTawcrootProcessGroup(pid, OsConstants.SIGKILL)
                    }
                    process.destroyForcibly()
                }
            } catch (_: Throwable) {
            }
        }
        cleanupState("stopped", "服务已停止")
        if (!ProotRuntimeBus.isTaskKeepAliveActive) {
            releaseLocks()
        }
    }

    private fun cleanupState(status: String, message: String) {
        ProotRuntimeBus.isRunning = false
        ProotRuntimeBus.currentPid = -1L
        ProotRuntimeBus.startedAtMs = 0L
        ProotRuntimeBus.emitState(
            mapOf(
                "type" to "server",
                "status" to status,
                "running" to false,
                "pid" to -1L,
                "port" to ProotRuntimeBus.currentPort,
                "message" to message
            )
        )
    }

    private fun startNotificationTicker() {
        stopNotificationTicker()
        notificationTicker = scheduler.scheduleWithFixedDelay(
            {
                if (ProotRuntimeBus.isRunning && !ProotRuntimeBus.isTaskKeepAliveActive) {
                    updateRunningNotification()
                }
            },
            30,
            30,
            TimeUnit.SECONDS
        )
    }

    private fun stopNotificationTicker() {
        notificationTicker?.cancel(false)
        notificationTicker = null
    }

    private fun updateRunningNotification() {
        val uptimeSec = ProotRuntimeBus.uptimeMs() / 1000
        val h = uptimeSec / 3600
        val m = (uptimeSec % 3600) / 60
        val uptimeText = if (h > 0) "${h}h ${m}m" else "${m}m"
        updateNotification(
            title = "Veloce Lab 运行中 · ${ProotRuntimeBus.currentEngine}",
            content = "127.0.0.1:${ProotRuntimeBus.currentPort} · ${ProotRuntimeBus.currentMode.uppercase()} · 已运行 $uptimeText",
            showStopAction = true
        )
    }

    private fun extractPid(process: Process): Long {
        return try {
            val field = process.javaClass.getDeclaredField("pid")
            field.isAccessible = true
            field.getInt(process).toLong()
        } catch (_: Throwable) {
            -1L
        }
    }

    private fun acquireLocks() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            if (wakeLock == null) {
                wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "VeloceLabGo::ProotKeepAlive")
            }
            if (wakeLock?.isHeld == false) {
                wakeLock?.acquire(24 * 60 * 60 * 1000L)
            }
        } catch (_: Throwable) {
        }

        try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            if (wifiLock == null) {
                val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                } else {
                    @Suppress("DEPRECATION")
                    WifiManager.WIFI_MODE_FULL_HIGH_PERF
                }
                wifiLock = wm.createWifiLock(mode, "VeloceLabGo::WifiKeepAlive")
            }
            if (wifiLock?.isHeld == false) {
                wifiLock?.acquire()
            }
        } catch (_: Throwable) {
        }
    }

    private fun releaseLocks() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Throwable) {
        }
        try {
            if (wifiLock?.isHeld == true) {
                wifiLock?.release()
            }
        } catch (_: Throwable) {
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Veloce Lab 运行与保活通知",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "常驻显示 Veloce Lab PRoot 后端运行状态，防止后台被系统回收"
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(channel)
        }
    }

    private fun updateNotification(title: String, content: String, showStopAction: Boolean) {
        val nm = getSystemService(NotificationManager::class.java)
        nm.notify(NOTIFICATION_ID, buildNotification(title, content, showStopAction))
    }

    private fun buildNotification(
        title: String,
        content: String,
        showStopAction: Boolean
    ): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            this,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(content)
            .setSmallIcon(android.R.drawable.stat_notify_sync)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(openPending)
            .addAction(android.R.drawable.ic_menu_view, "打开工作台", openPending)

        if (showStopAction) {
            val stopIntent = Intent(this, ProotForegroundService::class.java).apply {
                action = ACTION_STOP
            }
            val stopPending = PendingIntent.getService(
                this,
                1,
                stopIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "停止服务", stopPending)
        }

        return builder.build()
    }

    override fun onDestroy() {
        stopServerProcess()
        stopNotificationTicker()
        releaseLocks()
        scheduler.shutdownNow()
        executor.shutdownNow()
        super.onDestroy()
    }
}
