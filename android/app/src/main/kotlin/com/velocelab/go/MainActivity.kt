package com.velocelab.go

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.velocelab.go/proot"
        private const val LOG_EVENT_CHANNEL = "com.velocelab.go/proot_logs"
        private const val STATE_EVENT_CHANNEL = "com.velocelab.go/proot_state"
        private const val PTY_EVENT_CHANNEL = "com.velocelab.go/pty_events"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val workerExecutor = Executors.newCachedThreadPool()

    private var logSink: EventChannel.EventSink? = null
    private var stateSink: EventChannel.EventSink? = null
    private var ptySink: EventChannel.EventSink? = null

    private val logListener = object : ProotRuntimeBus.LogListener {
        override fun onLog(stream: String, line: String) {
            mainHandler.post {
                logSink?.success(
                    mapOf(
                        "timestamp" to System.currentTimeMillis(),
                        "stream" to stream,
                        "line" to line
                    )
                )
            }
        }
    }

    private val stateListener = object : ProotRuntimeBus.StateListener {
        override fun onState(payload: Map<String, Any?>) {
            mainHandler.post {
                stateSink?.success(payload)
            }
        }
    }

    private val ptyListener = object : PtySessionManager.PtyEventListener {
        override fun onPtyEvent(payload: Map<String, Any?>) {
            mainHandler.post {
                ptySink?.success(payload)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        requestNotificationPermissionIfNeeded()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                handleMethodCall(call, result)
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, LOG_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    logSink = events
                    ProotRuntimeBus.addLogListener(logListener)
                }

                override fun onCancel(arguments: Any?) {
                    ProotRuntimeBus.removeLogListener(logListener)
                    logSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, STATE_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    stateSink = events
                    ProotRuntimeBus.addStateListener(stateListener)
                }

                override fun onCancel(arguments: Any?) {
                    ProotRuntimeBus.removeStateListener(stateListener)
                    stateSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, PTY_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    ptySink = events
                    PtySessionManager.addListener(ptyListener)
                }

                override fun onCancel(arguments: Any?) {
                    PtySessionManager.removeListener(ptyListener)
                    ptySink = null
                }
            })
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    100
                )
            }
        }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getEnvironmentStatus" -> {
                workerExecutor.execute {
                    val env = ProotEnvironment(applicationContext)
                    val status = mapOf(
                        "tawcrootBinaryReady" to env.isTawcrootBinaryAvailable(),
                        "prootBinaryReady" to env.isProotBinaryAvailable(),
                        "activeEngine" to ProotRuntimeBus.currentEngine,
                        "rootfsInstalled" to env.isRootfsInstalled(),
                        "nodeInstalled" to env.isNodeInstalled(),
                        "veloceInstalled" to env.isVeloceInstalled(),
                        "arch" to env.detectUbuntuArch(),
                        "diskUsageBytes" to env.calculateDiskUsageBytes(),
                        "serverRunning" to ProotRuntimeBus.isRunning,
                        "serverPid" to ProotRuntimeBus.currentPid,
                        "serverPort" to ProotRuntimeBus.currentPort,
                        "serverUptimeMs" to ProotRuntimeBus.uptimeMs(),
                        "nativeLibDir" to env.nativeLibDir.absolutePath,
                        "rootfsDir" to env.rootfsDir.absolutePath,
                        "ignoringBatteryOptimizations" to isIgnoringBatteryOptimizations(),
                        "notificationsEnabled" to areNotificationsEnabled()
                    )
                    mainHandler.post { result.success(status) }
                }
            }

            "bootstrapEnvironment" -> {
                val config = BootstrapConfig(
                    useChinaMirror = call.argument<Boolean>("useChinaMirror") ?: true,
                    repoUrl = call.argument<String>("repoUrl")
                        ?: "https://github.com/veloce-ailab/veloce-lab.git",
                    branch = call.argument<String>("branch") ?: "main",
                    port = call.argument<Int>("port") ?: 3000,
                    bindSdcard = call.argument<Boolean>("bindSdcard") ?: false,
                    useProotCompat = call.argument<Boolean>("useProotCompat") ?: false,
                    customRootfsUrl = call.argument<String>("customRootfsUrl")
                )
                runBootstrap(config, result)
            }

            "startServer" -> {
                val port = call.argument<Int>("port") ?: 3000
                val bindSdcard = call.argument<Boolean>("bindSdcard") ?: false
                val useProotCompat = call.argument<Boolean>("useProotCompat") ?: false
                startProotService(port, bindSdcard, useProotCompat)
                result.success(true)
            }

            "stopServer" -> {
                stopProotService()
                result.success(true)
            }

            "execCommand" -> {
                val command = call.argument<String>("command") ?: ""
                val workDir = call.argument<String>("workDir") ?: "/opt/veloce-lab"
                val bindSdcard = call.argument<Boolean>("bindSdcard") ?: false
                val useProotCompat = call.argument<Boolean>("useProotCompat") ?: false
                execInProot(command, workDir, bindSdcard, useProotCompat, result)
            }

            "updateVeloceLab" -> {
                val bindSdcard = call.argument<Boolean>("bindSdcard") ?: false
                val useProotCompat = call.argument<Boolean>("useProotCompat") ?: false
                execInProot(
                    command = "/usr/local/bin/veloce-update.sh",
                    workDir = "/opt/veloce-lab",
                    bindSdcard = bindSdcard,
                    useProotCompat = useProotCompat,
                    result = result,
                    keepAliveTitle = "Veloce Lab Go · 正在更新",
                    keepAliveContent = "正在拉取最新代码并按依赖顺序构建..."
                )
            }

            "buildVeloceLab" -> {
                val bindSdcard = call.argument<Boolean>("bindSdcard") ?: false
                val useProotCompat = call.argument<Boolean>("useProotCompat") ?: false
                val env = ProotEnvironment(applicationContext)
                env.writeHelperScripts(BootstrapConfig(bindSdcard = bindSdcard, useProotCompat = useProotCompat))
                execInProot(
                    command = "/usr/local/bin/veloce-build.sh",
                    workDir = "/opt/veloce-lab",
                    bindSdcard = bindSdcard,
                    useProotCompat = useProotCompat,
                    result = result,
                    keepAliveTitle = "Veloce Lab Go · 正在构建",
                    keepAliveContent = "正在按依赖顺序构建 Veloce Lab 工作区..."
                )
            }

            "reinstallVeloce" -> {
                // The caller stops the server before asking for this, and waits
                // for the stop to land: stopping again here would race the
                // installer against a process that is still shutting down.
                val bindSdcard = call.argument<Boolean>("bindSdcard") ?: false
                val useProotCompat = call.argument<Boolean>("useProotCompat") ?: false
                val keepData = call.argument<Boolean>("keepData") ?: true
                val upgrade = call.argument<Boolean>("upgrade") ?: false
                val env = ProotEnvironment(applicationContext)
                val cfg = BootstrapConfig(
                    port = call.argument<Int>("port") ?: 3000,
                    bindSdcard = bindSdcard,
                    useProotCompat = useProotCompat
                )
                env.writeHelperScripts(cfg)
                // Rewriting the deployment files is what makes a reinstall pick
                // up plugins edited in yumeri.json, while keepData leaves the
                // database and file storage untouched.
                val skipped = env.prepareDeployment(cfg)
                ProotRuntimeBus.emitLog(
                    "system",
                    if (keepData) {
                        "开始重装 Veloce Lab 本体（保留 data 目录）..."
                    } else {
                        "开始重装 Veloce Lab 本体（将清空 data 目录）..."
                    }
                )
                if (skipped.isNotEmpty()) {
                    ProotRuntimeBus.emitLog(
                        "system",
                        "已跳过尚未发布的插件: ${skipped.joinToString(", ")}"
                    )
                }
                execInProot(
                    command = "/usr/local/bin/veloce-install-app.sh " +
                        "${cfg.port} ${if (keepData) 1 else 0} ${if (upgrade) 1 else 0}",
                    workDir = "/opt/veloce-lab",
                    bindSdcard = bindSdcard,
                    useProotCompat = useProotCompat,
                    result = result,
                    keepAliveTitle = "Veloce Lab Go · 正在重装",
                    keepAliveContent = if (keepData) {
                        "正在重装本体并保留 data 目录..."
                    } else {
                        "正在重装本体并清空 data 目录..."
                    }
                )
            }

            "checkPluginUpdates" -> {
                val names = call.argument<List<String>>("plugins") ?: emptyList()
                val registry = call.argument<String>("registry")
                val env = ProotEnvironment(applicationContext)
                // Fall back to what this deployment declares, so the check also
                // works when the caller only wants "whatever is installed".
                val targets = if (names.isEmpty()) {
                    try {
                        YumeriManifest.pluginsOf(env.readYumeriConfig())
                    } catch (_: Throwable) {
                        emptyList()
                    }
                } else {
                    names
                }
                workerExecutor.execute {
                    val results = PluginUpdateChecker.check(
                        plugins = targets,
                        installedVersion = { env.installedPluginVersion(it) },
                        registry = registry
                    )
                    mainHandler.post { result.success(results) }
                }
            }

            "requestIgnoreBatteryOptimizations" -> {
                requestIgnoreBatteryOptimizations()
                result.success(true)
            }

            "openNotificationSettings" -> {
                openNotificationSettings()
                result.success(true)
            }

            "readYumeriConfig" -> {
                workerExecutor.execute {
                    val env = ProotEnvironment(applicationContext)
                    val content = env.readYumeriConfig()
                    mainHandler.post { result.success(content) }
                }
            }

            "writeYumeriConfig" -> {
                val content = call.argument<String>("content") ?: ""
                workerExecutor.execute {
                    try {
                        val env = ProotEnvironment(applicationContext)
                        env.writeYumeriConfig(content)
                        mainHandler.post { result.success(true) }
                    } catch (e: Throwable) {
                        mainHandler.post { result.error("WRITE_FAILED", e.message, null) }
                    }
                }
            }

            "resetEnvironment" -> {
                stopProotService()
                workerExecutor.execute {
                    try {
                        Thread.sleep(500)
                        val env = ProotEnvironment(applicationContext)
                        env.resetEnvironment()
                        ProotRuntimeBus.emitLog("system", "PRoot 环境已重置")
                        mainHandler.post { result.success(true) }
                    } catch (e: Throwable) {
                        mainHandler.post { result.error("RESET_FAILED", e.message, null) }
                    }
                }
            }

            "ptyCreate" -> {
                val sessionId = call.argument<String>("sessionId") ?: ""
                val workDir = call.argument<String>("workDir") ?: "/root/workspace"
                val bindSdcard = call.argument<Boolean>("bindSdcard") ?: false
                val useProotCompat = call.argument<Boolean>("useProotCompat") ?: false
                val rows = call.argument<Int>("rows") ?: 24
                val cols = call.argument<Int>("cols") ?: 80
                if (sessionId.isBlank()) {
                    result.error("INVALID_ARGS", "sessionId 不能为空", null)
                    return
                }
                workerExecutor.execute {
                    try {
                        PtySessionManager.createSession(
                            context = applicationContext,
                            sessionId = sessionId,
                            workDir = workDir,
                            bindSdcard = bindSdcard,
                            useProotCompat = useProotCompat,
                            rows = rows,
                            cols = cols
                        )
                        mainHandler.post { result.success(true) }
                    } catch (e: Throwable) {
                        mainHandler.post { result.error("PTY_CREATE_FAILED", e.message, null) }
                    }
                }
            }

            "ptyWrite" -> {
                val sessionId = call.argument<String>("sessionId") ?: ""
                val data = call.argument<ByteArray>("data") ?: ByteArray(0)
                if (sessionId.isNotEmpty() && data.isNotEmpty()) {
                    workerExecutor.execute {
                        PtySessionManager.write(sessionId, data)
                    }
                }
                result.success(true)
            }

            "ptyResize" -> {
                val sessionId = call.argument<String>("sessionId") ?: ""
                val rows = call.argument<Int>("rows") ?: 24
                val cols = call.argument<Int>("cols") ?: 80
                if (sessionId.isNotEmpty()) {
                    workerExecutor.execute {
                        PtySessionManager.resize(sessionId, rows, cols)
                    }
                }
                result.success(true)
            }

            "ptyClose" -> {
                val sessionId = call.argument<String>("sessionId") ?: ""
                if (sessionId.isNotEmpty()) {
                    workerExecutor.execute {
                        PtySessionManager.closeSession(sessionId)
                    }
                }
                result.success(true)
            }

            "ptyList" -> {
                result.success(PtySessionManager.listActiveSessionIds())
            }

            else -> result.notImplemented()
        }
    }

    private fun startProotService(
        port: Int,
        bindSdcard: Boolean,
        useProotCompat: Boolean
    ) {
        val intent = Intent(this, ProotForegroundService::class.java).apply {
            action = ProotForegroundService.ACTION_START
            putExtra(ProotForegroundService.EXTRA_PORT, port)
            putExtra(ProotForegroundService.EXTRA_BIND_SDCARD, bindSdcard)
            putExtra(ProotForegroundService.EXTRA_USE_PROOT_COMPAT, useProotCompat)
        }
        ContextCompat.startForegroundService(this, intent)
    }

    private fun stopProotService() {
        val intent = Intent(this, ProotForegroundService::class.java).apply {
            action = ProotForegroundService.ACTION_STOP
        }
        startService(intent)
    }

    private fun startTaskKeepAlive(title: String, content: String) {
        try {
            val intent = Intent(this, ProotForegroundService::class.java).apply {
                action = ProotForegroundService.ACTION_TASK_START
                putExtra(ProotForegroundService.EXTRA_TITLE, title)
                putExtra(ProotForegroundService.EXTRA_CONTENT, content)
            }
            ContextCompat.startForegroundService(this, intent)
        } catch (_: Throwable) {
        }
    }

    private fun updateTaskKeepAlive(title: String, content: String) {
        try {
            val intent = Intent(this, ProotForegroundService::class.java).apply {
                action = ProotForegroundService.ACTION_TASK_UPDATE
                putExtra(ProotForegroundService.EXTRA_TITLE, title)
                putExtra(ProotForegroundService.EXTRA_CONTENT, content)
            }
            startService(intent)
        } catch (_: Throwable) {
        }
    }

    private fun stopTaskKeepAlive() {
        try {
            val intent = Intent(this, ProotForegroundService::class.java).apply {
                action = ProotForegroundService.ACTION_TASK_STOP
            }
            startService(intent)
        } catch (_: Throwable) {
        }
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    private fun areNotificationsEnabled(): Boolean {
        return NotificationManagerCompat.from(this).areNotificationsEnabled()
    }

    @SuppressLint("BatteryLife")
    private fun requestIgnoreBatteryOptimizations() {
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:$packageName")
            }
            startActivity(intent)
        } catch (_: Throwable) {
            try {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            } catch (_: Throwable) {
            }
        }
    }

    private fun openNotificationSettings() {
        try {
            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            }
            startActivity(intent)
        } catch (_: Throwable) {
        }
    }

    private fun runBootstrap(config: BootstrapConfig, result: MethodChannel.Result) {
        startTaskKeepAlive("Veloce Lab Go · 正在初始化", "正在准备 Ubuntu 26.04 容器环境...")
        workerExecutor.execute {
            val env = ProotEnvironment(applicationContext)
            try {
                env.ensureBaseDirectories()

                if (!env.isAnyContainerRuntimeAvailable()) {
                    throw IllegalStateException(
                        "未检测到容器原生二进制 (libtawcroot.so / libproot.so)。请先运行 scripts/fetch_proot_libs.sh 下载原生库并重新打包 APK。"
                    )
                }

                val engine = env.resolveEngine(config.useProotCompat)
                ProotRuntimeBus.currentEngine = engine
                val engineLabel = if (engine == "tawcroot") "tawcroot" else "PRoot (兼容模式)"
                ProotRuntimeBus.emitLog("system", "本次初始化使用容器引擎: $engineLabel")

                // Step 1: Download & extract Ubuntu 26.04 rootfs
                if (!env.isRootfsInstalled()) {
                    val tarball = File(env.cacheDir, "ubuntu-base.tar.gz")
                    emitSetupProgress("downloadingRootfs", 5, "正在下载 Ubuntu 26.04 rootfs...")
                    env.downloadRootfsWithFallback(
                        config = config,
                        destFile = tarball,
                        onLog = { msg -> ProotRuntimeBus.emitLog("system", msg) },
                        onProgress = { pct, msg ->
                            emitSetupProgress("downloadingRootfs", (pct * 0.25).toInt(), msg)
                        }
                    )

                    emitSetupProgress("extractingRootfs", 26, "正在解压 Ubuntu 26.04 rootfs...")
                    env.extractTarGz(tarball, env.rootfsDir) { pct, msg ->
                        emitSetupProgress("extractingRootfs", 25 + (pct * 0.20).toInt(), msg)
                    }
                    tarball.delete()
                    env.configureRootfsBase(config)
                } else {
                    env.writeHelperScripts(config)
                    ProotRuntimeBus.emitLog("system", "检测到已有 Ubuntu rootfs，跳过下载与解压")
                }

                // Step 2: Install Node.js 24 LTS + git + build-essential + corepack inside container
                if (!env.isNodeInstalled()) {
                    emitSetupProgress("installingNode", 50, "正在使用 $engineLabel 安装 Node.js 24 LTS、Git 与构建依赖...")
                    val code = runProotCommandSync(
                        env = env,
                        command = listOf("/bin/bash", "/usr/local/bin/veloce-install-runtime.sh"),
                        workDir = "/root",
                        bindSdcard = config.bindSdcard,
                        useProotCompat = config.useProotCompat
                    )
                    if (code != 0) {
                        throw IllegalStateException("安装 Node.js 运行时失败 (exitCode=$code)")
                    }
                } else {
                    ProotRuntimeBus.emitLog("system", "检测到已安装 Node.js，跳过运行时安装")
                }

                // Step 3: write the manifest-driven deployment and install the
                // declared plugin packages. Nothing is cloned: yumeri.json is
                // the input, so the installed set is exactly what it declares.
                emitSetupProgress("installingDeps", 75, "正在按 yumeri.json 安装 Veloce Lab 插件...")
                val skipped = env.prepareDeployment(config)
                if (skipped.isNotEmpty()) {
                    ProotRuntimeBus.emitLog(
                        "system",
                        "已跳过尚未发布的插件: ${skipped.joinToString(", ")}"
                    )
                }
                val appCode = runProotCommandSync(
                    env = env,
                    command = listOf(
                        "/bin/bash",
                        "/usr/local/bin/veloce-install-app.sh",
                        config.port.toString(),
                        "1",
                        "0"
                    ),
                    workDir = "/root",
                    bindSdcard = config.bindSdcard,
                    useProotCompat = config.useProotCompat
                )
                if (appCode != 0) {
                    throw IllegalStateException("安装 Veloce Lab 依赖失败 (exitCode=$appCode)")
                }

                emitSetupProgress("ready", 100, "容器环境与 Veloce Lab 安装完成！")
                mainHandler.post { result.success(true) }
            } catch (e: Throwable) {
                ProotRuntimeBus.emitLog("stderr", "初始化失败: ${e.message}")
                emitSetupProgress("error", 0, e.message ?: "初始化失败")
                mainHandler.post { result.error("BOOTSTRAP_FAILED", e.message, null) }
            } finally {
                stopTaskKeepAlive()
            }
        }
    }

    private fun execInProot(
        command: String,
        workDir: String,
        bindSdcard: Boolean,
        useProotCompat: Boolean,
        result: MethodChannel.Result,
        keepAliveTitle: String? = null,
        keepAliveContent: String? = null
    ) {
        if (keepAliveTitle != null) {
            startTaskKeepAlive(keepAliveTitle, keepAliveContent ?: "正在执行容器任务...")
        }
        workerExecutor.execute {
            val env = ProotEnvironment(applicationContext)
            try {
                ProotRuntimeBus.emitLog("system", "$ $command")
                val outputBuffer = StringBuilder()
                val pb = env.buildProotProcessBuilder(
                    command = listOf("/bin/bash", "-lc", command),
                    workDir = workDir,
                    bindSdcard = bindSdcard,
                    useProotCompat = useProotCompat
                )
                pb.redirectErrorStream(true)
                val proc = pb.start()
                BufferedReader(InputStreamReader(proc.inputStream, Charsets.UTF_8)).use { reader ->
                    var line: String? = reader.readLine()
                    while (line != null) {
                        outputBuffer.append(line).append('\n')
                        ProotRuntimeBus.emitLog("stdout", line)
                        line = reader.readLine()
                    }
                }
                val exitCode = proc.waitFor()
                mainHandler.post {
                    result.success(
                        mapOf(
                            "exitCode" to exitCode,
                            "output" to outputBuffer.toString()
                        )
                    )
                }
            } catch (e: Throwable) {
                ProotRuntimeBus.emitLog("stderr", "执行命令失败: ${e.message}")
                mainHandler.post { result.error("EXEC_FAILED", e.message, null) }
            } finally {
                if (keepAliveTitle != null) {
                    stopTaskKeepAlive()
                }
            }
        }
    }

    private fun runProotCommandSync(
        env: ProotEnvironment,
        command: List<String>,
        workDir: String,
        bindSdcard: Boolean,
        useProotCompat: Boolean
    ): Int {
        val pb = env.buildProotProcessBuilder(command, workDir, bindSdcard, useProotCompat)
        pb.redirectErrorStream(true)
        val proc = pb.start()
        BufferedReader(InputStreamReader(proc.inputStream, Charsets.UTF_8)).use { reader ->
            var line: String? = reader.readLine()
            while (line != null) {
                ProotRuntimeBus.emitLog("stdout", line)
                line = reader.readLine()
            }
        }
        return proc.waitFor()
    }

    private fun emitSetupProgress(stage: String, progress: Int, message: String) {
        updateTaskKeepAlive("Veloce Lab Go · 初始化 ($progress%)", message)
        ProotRuntimeBus.emitState(
            mapOf(
                "type" to "setup",
                "stage" to stage,
                "progress" to progress,
                "message" to message
            )
        )
    }

    override fun onDestroy() {
        ProotRuntimeBus.removeLogListener(logListener)
        ProotRuntimeBus.removeStateListener(stateListener)
        PtySessionManager.removeListener(ptyListener)
        workerExecutor.shutdownNow()
        super.onDestroy()
    }
}
