package com.velocelab.go

import android.content.Context
import android.os.Build
import android.system.Os
import org.apache.commons.compress.archivers.tar.TarArchiveEntry
import org.apache.commons.compress.archivers.tar.TarArchiveInputStream
import org.apache.commons.compress.compressors.gzip.GzipCompressorInputStream
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

data class BootstrapConfig(
    val useChinaMirror: Boolean = true,
    val repoUrl: String = "https://github.com/veloce-ailab/veloce-lab.git",
    val branch: String = "main",
    val port: Int = 3000,
    val bindSdcard: Boolean = false,
    val useProotCompat: Boolean = false,
    val customRootfsUrl: String? = null,
    val nodeVersion: String = "24.9.0"
)

data class PtyLaunchSpec(
    val executable: String,
    val args: List<String>,
    val env: List<String>,
    val hostCwd: String
)

class ProotEnvironment(private val context: Context) {

    val rootDir: File = File(context.filesDir, "proot_env")
    val rootfsDir: File = File(rootDir, "rootfs")
    val tmpDir: File = File(rootDir, "tmp")
    val fakeProcDir: File = File(rootDir, "fake-proc")
    val cacheDir: File = File(context.cacheDir, "proot-cache")

    val nativeLibDir: File = File(context.applicationInfo.nativeLibraryDir)
    val tawcrootBinary: File = File(nativeLibDir, "libtawcroot.so")
    val prootBinary: File = File(nativeLibDir, "libproot.so")
    val prootLoader: File = File(nativeLibDir, "libproot-loader.so")

    val veloceDirInRootfs: File = File(rootfsDir, "opt/veloce-lab")
    val yumeriConfigFile: File = File(veloceDirInRootfs, "yumeri.json")
    val rootfsMarker: File = File(rootfsDir, ".veloce_rootfs_ready_v2")
    val nodeMarker: File = File(rootfsDir, "usr/local/bin/node")
    val veloceMarker: File = File(veloceDirInRootfs, ".veloce_deps_ready")

    fun detectUbuntuArch(): String {
        val abis = Build.SUPPORTED_ABIS
        for (abi in abis) {
            when (abi) {
                "arm64-v8a" -> return "arm64"
                "x86_64" -> return "amd64"
            }
        }
        return "arm64"
    }

    fun detectNodeArch(): String {
        return when (detectUbuntuArch()) {
            "amd64" -> "x64"
            else -> "arm64"
        }
    }

    fun isTawcrootBinaryAvailable(): Boolean {
        return tawcrootBinary.exists() && tawcrootBinary.canExecute()
    }

    fun isProotBinaryAvailable(): Boolean {
        return prootBinary.exists() && prootBinary.canExecute()
    }

    fun isAnyContainerRuntimeAvailable(): Boolean {
        return isTawcrootBinaryAvailable() || isProotBinaryAvailable()
    }

    fun resolveEngine(useProotCompat: Boolean): String {
        return if (!useProotCompat && isTawcrootBinaryAvailable()) {
            "tawcroot"
        } else {
            "proot"
        }
    }

    fun isRootfsInstalled(): Boolean {
        return rootfsMarker.exists() && File(rootfsDir, "bin/bash").exists()
    }

    fun isNodeInstalled(): Boolean {
        return nodeMarker.exists()
    }

    fun isVeloceInstalled(): Boolean {
        return veloceMarker.exists() && File(veloceDirInRootfs, "package.json").exists()
    }

    fun getRootfsCandidateUrls(config: BootstrapConfig): List<String> {
        if (!config.customRootfsUrl.isNullOrBlank()) {
            return listOf(config.customRootfsUrl)
        }
        val arch = detectUbuntuArch()
        val f1 = "ubuntu-base-26.04.1-base-$arch.tar.gz"
        val f2 = "ubuntu-base-26.04-base-$arch.tar.gz"
        return if (config.useChinaMirror) {
            listOf(
                "https://mirrors.tuna.tsinghua.edu.cn/ubuntu-cdimage/ubuntu-base/releases/26.04/release/$f1",
                "https://mirrors.tuna.tsinghua.edu.cn/ubuntu-cdimage/ubuntu-base/releases/26.04/release/$f2",
                "https://mirrors.ustc.edu.cn/ubuntu-cdimage/ubuntu-base/releases/26.04/release/$f1",
                "https://cdimage.ubuntu.com/ubuntu-base/releases/26.04/release/$f1"
            )
        } else {
            listOf(
                "https://cdimage.ubuntu.com/ubuntu-base/releases/26.04/release/$f1",
                "https://cdimage.ubuntu.com/ubuntu-base/releases/26.04/release/$f2"
            )
        }
    }

    fun downloadRootfsWithFallback(
        config: BootstrapConfig,
        destFile: File,
        onLog: (String) -> Unit,
        onProgress: (percent: Int, message: String) -> Unit
    ) {
        val urls = getRootfsCandidateUrls(config)
        var lastError: Throwable? = null
        for (url in urls) {
            try {
                onLog("尝试下载 rootfs: $url")
                downloadFile(url, destFile, onProgress)
                return
            } catch (e: Throwable) {
                lastError = e
                onLog("下载失败 (${e.message})，切换下一个镜像源...")
            }
        }
        throw IllegalStateException("所有 rootfs 镜像源均下载失败: ${lastError?.message}", lastError)
    }

    fun ensureBaseDirectories() {
        rootDir.mkdirs()
        rootfsDir.mkdirs()
        tmpDir.mkdirs()
        fakeProcDir.mkdirs()
        cacheDir.mkdirs()
        writeFakeProcFiles()
    }

    private fun writeFakeProcFiles() {
        // Android SELinux restricts reading several /proc files; bind fake files so Node.js & tools work smoothly.
        val cpus = Runtime.getRuntime().availableProcessors().coerceAtLeast(1)
        val statBuilder = StringBuilder()
        statBuilder.append("cpu  1000 0 1000 100000 0 0 0 0 0 0\n")
        for (i in 0 until cpus) {
            statBuilder.append("cpu$i 500 0 500 50000 0 0 0 0 0 0\n")
        }
        statBuilder.append("intr 0\nctxt 10000\nbtime 1700000000\nprocesses 100\nprocs_running 1\nprocs_blocked 0\n")

        File(fakeProcDir, "stat").writeText(statBuilder.toString())
        File(fakeProcDir, "loadavg").writeText("0.15 0.10 0.05 1/100 1000\n")
        File(fakeProcDir, "uptime").writeText("12345.67 23456.78\n")
        File(fakeProcDir, "version").writeText("Linux version 6.6.0-android-proot (gcc) #1 SMP PREEMPT\n")
        File(fakeProcDir, "vmstat").writeText("nr_free_pages 50000\nnr_inactive_anon 10000\nnr_active_anon 20000\n")
    }

    fun downloadFile(
        urlStr: String,
        destFile: File,
        onProgress: (percent: Int, message: String) -> Unit
    ) {
        destFile.parentFile?.mkdirs()
        var currentUrl = urlStr
        var redirects = 0
        var connection: HttpURLConnection

        while (true) {
            connection = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 30_000
                readTimeout = 60_000
                instanceFollowRedirects = false
                setRequestProperty("User-Agent", "VeloceLabGo/0.1 (Android PRoot)")
            }
            val code = connection.responseCode
            if (code in 300..399) {
                val location = connection.getHeaderField("Location")
                    ?: throw IllegalStateException("HTTP $code without Location header")
                connection.disconnect()
                currentUrl = URL(URL(currentUrl), location).toString()
                redirects++
                if (redirects > 8) throw IllegalStateException("Too many HTTP redirects")
            } else if (code in 200..299) {
                break
            } else {
                connection.disconnect()
                throw IllegalStateException("HTTP $code downloading $currentUrl")
            }
        }

        val totalBytes = connection.contentLengthLong
        val tempFile = File(destFile.parentFile, "${destFile.name}.part")
        try {
            BufferedInputStream(connection.inputStream, 65536).use { input ->
                BufferedOutputStream(FileOutputStream(tempFile), 65536).use { output ->
                    val buffer = ByteArray(65536)
                    var downloaded = 0L
                    var lastPercent = -1
                    while (true) {
                        val read = input.read(buffer)
                        if (read == -1) break
                        output.write(buffer, 0, read)
                        downloaded += read
                        if (totalBytes > 0) {
                            val pct = ((downloaded * 100) / totalBytes).toInt().coerceIn(0, 100)
                            if (pct != lastPercent) {
                                lastPercent = pct
                                val mbDone = String.format("%.1f", downloaded / 1048576.0)
                                val mbTotal = String.format("%.1f", totalBytes / 1048576.0)
                                onProgress(pct, "正在下载 rootfs ($mbDone / $mbTotal MB)")
                            }
                        }
                    }
                }
            }
            if (destFile.exists()) destFile.delete()
            if (!tempFile.renameTo(destFile)) {
                tempFile.copyTo(destFile, overwrite = true)
                tempFile.delete()
            }
        } finally {
            connection.disconnect()
        }
    }

    fun extractTarGz(
        tarGzFile: File,
        targetDir: File,
        onProgress: (percent: Int, message: String) -> Unit
    ) {
        if (targetDir.exists()) {
            targetDir.deleteRecursively()
        }
        targetDir.mkdirs()
        val totalSize = tarGzFile.length().coerceAtLeast(1L)
        var entryCount = 0
        val pendingHardlinks = mutableListOf<Triple<File, File, Int>>()

        FileInputStream(tarGzFile).use { fis ->
            val countingStream = object : BufferedInputStream(fis, 65536) {
                var bytesReadTotal = 0L
                override fun read(b: ByteArray, off: Int, len: Int): Int {
                    val r = super.read(b, off, len)
                    if (r > 0) bytesReadTotal += r
                    return r
                }
            }
            GzipCompressorInputStream(countingStream).use { gzis ->
                TarArchiveInputStream(gzis).use { tais ->
                    var lastPercent = -1
                    var entry: TarArchiveEntry? = tais.nextEntry
                    while (entry != null) {
                        val name = entry.name.removePrefix("./").removePrefix("/")
                        if (name.isNotEmpty() && !name.contains("..")) {
                            val outFile = File(targetDir, name)
                            when {
                                entry.isDirectory -> {
                                    outFile.mkdirs()
                                    applyMode(outFile, entry.mode)
                                }
                                entry.isSymbolicLink -> {
                                    outFile.parentFile?.mkdirs()
                                    if (outFile.exists() || isSymlink(outFile)) {
                                        outFile.delete()
                                    }
                                    try {
                                        Os.symlink(entry.linkName, outFile.absolutePath)
                                    } catch (_: Throwable) {
                                        // Best-effort symlink creation
                                    }
                                }
                                entry.isLink -> {
                                    val linkTarget = File(
                                        targetDir,
                                        entry.linkName.removePrefix("./").removePrefix("/")
                                    )
                                    if (linkTarget.exists() || isSymlink(linkTarget)) {
                                        createHardlinkOrFallback(linkTarget, outFile, entry.mode)
                                    } else {
                                        pendingHardlinks.add(Triple(linkTarget, outFile, entry.mode))
                                    }
                                }
                                entry.isFile -> {
                                    outFile.parentFile?.mkdirs()
                                    if (outFile.exists() || isSymlink(outFile)) {
                                        outFile.delete()
                                    }
                                    BufferedOutputStream(FileOutputStream(outFile), 32768).use { bos ->
                                        tais.copyTo(bos)
                                    }
                                    applyMode(outFile, entry.mode)
                                }
                            }
                        }

                        entryCount++
                        if (entryCount % 120 == 0) {
                            val pct = ((countingStream.bytesReadTotal * 100) / totalSize).toInt().coerceIn(0, 99)
                            if (pct != lastPercent) {
                                lastPercent = pct
                                onProgress(pct, "正在解压 Ubuntu rootfs ($entryCount 文件)...")
                            }
                        }
                        entry = tais.nextEntry
                    }
                }
            }
        }

        for ((linkTarget, outFile, mode) in pendingHardlinks) {
            createHardlinkOrFallback(linkTarget, outFile, mode)
        }

        onProgress(100, "Ubuntu rootfs 解压完成 ($entryCount 文件)")
    }

    private fun createHardlinkOrFallback(linkTarget: File, outFile: File, mode: Int) {
        outFile.parentFile?.mkdirs()
        if (outFile.exists() || isSymlink(outFile)) {
            outFile.delete()
        }
        try {
            Os.link(linkTarget.absolutePath, outFile.absolutePath)
            return
        } catch (_: Throwable) {
            // Android SELinux often denies link(2) on app_data_file.
            // Prefer a relative symlink (0 extra disk space and preserves target +x permissions),
            // which is critical for Ubuntu 26.04's multicall coreutils hardlinks.
        }
        try {
            val relTarget = linkTarget.toRelativeString(outFile.parentFile!!)
            Os.symlink(relTarget, outFile.absolutePath)
            return
        } catch (_: Throwable) {
        }
        if (linkTarget.exists()) {
            linkTarget.copyTo(outFile, overwrite = true)
            val effectiveMode = if (mode != 0) mode else 0b111_101_101
            applyMode(outFile, effectiveMode)
        }
    }

    private fun isSymlink(file: File): Boolean {
        return try {
            val lstat = Os.lstat(file.absolutePath)
            (lstat.st_mode and 0xF000) == 0xA000
        } catch (_: Throwable) {
            false
        }
    }

    private fun readSymlinkTarget(file: File): String? {
        return try {
            Os.readlink(file.absolutePath)
        } catch (_: Throwable) {
            null
        }
    }

    /**
     * Ubuntu 26.04 ships rust-coreutils (`0.8.0`) as default while pre-installing
     * standalone GNU coreutils (`/usr/bin/gnu*`). `rust-coreutils 0.8.0` reads the
     * kernel's raw `AT_EXECFN` (`/dev/fd/<n>` from `tawcroot`'s `execveat`), which
     * aborts with `coreutils: unknown program '3'`. Redirect all coreutils symlinks
     * to the pre-installed `/usr/bin/gnu*` binaries.
     */
    fun ensureGnuCoreutilsLinks() {
        val usrBin = File(rootfsDir, "usr/bin")
        val usrSbin = File(rootfsDir, "usr/sbin")
        if (!usrBin.isDirectory) return

        if (readSymlinkTarget(File(usrBin, "env")) == "gnuenv" &&
            readSymlinkTarget(File(usrBin, "mkdir")) == "gnumkdir"
        ) {
            return
        }

        val entries = usrBin.listFiles() ?: return
        for (file in entries) {
            val name = file.name
            if (!name.startsWith("gnu") || name.length <= 3) continue
            if (isSymlink(file) || !file.isFile) continue

            val utilName = name.removePrefix("gnu")
            val linkFile = File(usrBin, utilName)
            val target = readSymlinkTarget(linkFile)
            if (target != null &&
                (target.contains("/coreutils/") ||
                    target.endsWith("/coreutils") ||
                    target == "coreutils")
            ) {
                try {
                    linkFile.delete()
                    Os.symlink(name, linkFile.absolutePath)
                } catch (_: Throwable) {
                }
            }
        }

        val gnuChroot = File(usrSbin, "gnuchroot")
        if (gnuChroot.isFile && !isSymlink(gnuChroot)) {
            val binChroot = File(usrBin, "chroot")
            if (readSymlinkTarget(binChroot)?.contains("coreutils") == true) {
                try {
                    binChroot.delete()
                    Os.symlink("../sbin/gnuchroot", binChroot.absolutePath)
                } catch (_: Throwable) {
                }
            }
            val sbinChroot = File(usrSbin, "chroot")
            if ((!sbinChroot.exists() && !isSymlink(sbinChroot)) ||
                readSymlinkTarget(sbinChroot)?.contains("coreutils") == true
            ) {
                try {
                    if (sbinChroot.exists() || isSymlink(sbinChroot)) {
                        sbinChroot.delete()
                    }
                    Os.symlink("gnuchroot", sbinChroot.absolutePath)
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun applyMode(file: File, mode: Int) {
        try {
            Os.chmod(file.absolutePath, mode and 0x1FF)
        } catch (_: Throwable) {
            if ((mode and 0x49) != 0) {
                file.setExecutable(true, false)
            }
        }
    }

    fun configureRootfsBase(config: BootstrapConfig) {
        // DNS & hosts
        val etcDir = File(rootfsDir, "etc")
        etcDir.mkdirs()
        File(etcDir, "resolv.conf").writeText(
            """
            nameserver 223.5.5.5
            nameserver 119.29.29.29
            nameserver 8.8.8.8
            nameserver 1.1.1.1
            """.trimIndent() + "\n"
        )
        File(etcDir, "hosts").writeText(
            """
            127.0.0.1 localhost veloce-go
            ::1 localhost ip6-localhost ip6-loopback
            """.trimIndent() + "\n"
        )

        // Ensure /tmp and /opt exist with proper permissions
        val rootfsTmp = File(rootfsDir, "tmp")
        rootfsTmp.mkdirs()
        applyMode(rootfsTmp, 0b111_111_111)
        File(rootfsDir, "opt").mkdirs()
        File(rootfsDir, "root").mkdirs()
        File(rootfsDir, "root/workspace").mkdirs()
        File(rootfsDir, "usr/local/bin").mkdirs()

        configureAptSources(config)
        writeHelperScripts(config)
        ensureGnuCoreutilsLinks()
        rootfsMarker.writeText("ok\n")
    }

    fun configureAptSources(config: BootstrapConfig) {
        val aptConfDir = File(rootfsDir, "etc/apt/apt.conf.d")
        aptConfDir.mkdirs()
        // Disable _apt privilege drop inside PRoot to avoid permission/DNS issues on Android.
        File(aptConfDir, "99proot").writeText(
            """
            APT::Sandbox::User "root";
            Acquire::Retries "3";
            """.trimIndent() + "\n"
        )

        val sourcesDir = File(rootfsDir, "etc/apt/sources.list.d")
        sourcesDir.mkdirs()
        val arch = detectUbuntuArch()
        // Use HTTP for APT mirrors because ubuntu-base does not preinstall ca-certificates,
        // and APT verifies package integrity via Signed-By GPG keys.
        // Note: arm64 packages live in ubuntu-ports, while amd64 lives in ubuntu.
        val uri = when {
            arch == "arm64" && config.useChinaMirror -> "http://mirrors.tuna.tsinghua.edu.cn/ubuntu-ports/"
            arch == "arm64" -> "http://ports.ubuntu.com/ubuntu-ports/"
            config.useChinaMirror -> "http://mirrors.tuna.tsinghua.edu.cn/ubuntu/"
            else -> "http://archive.ubuntu.com/ubuntu/"
        }

        File(sourcesDir, "ubuntu.sources").writeText(
            """
            Types: deb
            URIs: $uri
            Suites: resolute resolute-updates resolute-backports resolute-security
            Components: main universe restricted multiverse
            Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
            """.trimIndent() + "\n"
        )
    }

    fun writeHelperScripts(config: BootstrapConfig) {
        configureAptSources(config)
        val binDir = File(rootfsDir, "usr/local/bin")
        binDir.mkdirs()

        val nodeArch = detectNodeArch()
        val nodeBaseUrl = if (config.useChinaMirror) {
            "https://npmmirror.com/mirrors/node"
        } else {
            "https://nodejs.org/dist"
        }
        val npmRegistry = if (config.useChinaMirror) {
            "https://registry.npmmirror.com"
        } else {
            "https://registry.npmjs.org"
        }

        val installRuntimeScript = File(binDir, "veloce-install-runtime.sh")
        installRuntimeScript.writeText(
            """
            #!/usr/bin/env bash
            set -euo pipefail
            export DEBIAN_FRONTEND=noninteractive
            export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

            echo "[Veloce Go] Updating apt package index..."
            apt-get update -y

            echo "[Veloce Go] Installing system dependencies (git, curl, python3, build tools)..."
            apt-get install -y --no-install-recommends \
              ca-certificates curl git xz-utils python3 python3-setuptools build-essential pkg-config make g++ procps bash iproute2

            if [ ! -x /usr/local/bin/node ]; then
              NODE_TAR="$(curl -fsSL "${nodeBaseUrl}/latest-v24.x/SHASUMS256.txt" | grep -oE "node-v24\\.[0-9]+\\.[0-9]+-linux-${nodeArch}\\.tar\\.xz" | head -n 1 || true)"
              if [ -n "${'$'}{NODE_TAR}" ]; then
                NODE_URL="${nodeBaseUrl}/latest-v24.x/${'$'}{NODE_TAR}"
              else
                NODE_TAR="node-v24.9.0-linux-${nodeArch}.tar.xz"
                NODE_URL="${nodeBaseUrl}/v24.9.0/${'$'}{NODE_TAR}"
              fi
              echo "[Veloce Go] Downloading ${'$'}{NODE_TAR}..."
              curl -fL --retry 3 -o "/tmp/${'$'}{NODE_TAR}" "${'$'}{NODE_URL}"
              echo "[Veloce Go] Extracting Node.js to /usr/local..."
              if ! (xz -dc "/tmp/${'$'}{NODE_TAR}" | tar -xf - -C /usr/local --strip-components=1 --no-same-owner --no-same-permissions --touch); then
                echo "[Veloce Go] tar failed under container, falling back to Python tarfile extractor..."
                python3 - "/tmp/${'$'}{NODE_TAR}" "/usr/local" << 'PYEOF'
import os, sys, tarfile

archive, dest = sys.argv[1], sys.argv[2]
with tarfile.open(archive, "r:xz") as tf:
    for m in tf.getmembers():
        parts = m.name.lstrip("./").split("/", 1)
        if len(parts) < 2 or not parts[1] or ".." in parts[1]:
            continue
        out = os.path.join(dest, parts[1])
        if m.isdir():
            os.makedirs(out, exist_ok=True)
        elif m.issym():
            os.makedirs(os.path.dirname(out), exist_ok=True)
            if os.path.lexists(out):
                os.unlink(out)
            os.symlink(m.linkname, out)
        elif m.islnk():
            os.makedirs(os.path.dirname(out), exist_ok=True)
            target_parts = m.linkname.lstrip("./").split("/", 1)
            if len(target_parts) >= 2:
                target = os.path.join(dest, target_parts[1])
                if os.path.lexists(out):
                    os.unlink(out)
                try:
                    os.link(target, out)
                except OSError:
                    os.symlink(os.path.relpath(target, os.path.dirname(out)), out)
        elif m.isfile():
            os.makedirs(os.path.dirname(out), exist_ok=True)
            if os.path.lexists(out):
                os.unlink(out)
            src = tf.extractfile(m)
            if src is not None:
                with src, open(out, "wb") as dst:
                    while True:
                        buf = src.read(65536)
                        if not buf:
                            break
                        dst.write(buf)
                try:
                    os.chmod(out, (m.mode & 0o777) or 0o644)
                except OSError:
                    pass
for bin_name in ("node", "npm", "npx", "corepack"):
    p = os.path.join(dest, "bin", bin_name)
    if os.path.exists(p) and not os.path.islink(p):
        try:
            os.chmod(p, 0o755)
        except OSError:
            pass
PYEOF
              fi
              rm -f "/tmp/${'$'}{NODE_TAR}"
            fi

            echo "[Veloce Go] Node version: $(node -v)"
            echo "[Veloce Go] Configuring npm registry & corepack..."
            npm config set registry "${npmRegistry}" || true
            export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
            export COREPACK_NPM_REGISTRY="${npmRegistry}"
            if ! command -v corepack >/dev/null 2>&1; then
              npm install -g corepack
            fi
            corepack enable || true
            echo "[Veloce Go] Runtime environment ready!"
            """.trimIndent() + "\n"
        )
        applyMode(installRuntimeScript, 0b111_101_101)

        val installAppScript = File(binDir, "veloce-install-app.sh")
        installAppScript.writeText(
            """
            #!/usr/bin/env bash
            # Install (or reinstall) the Veloce Lab application.
            #
            # Nothing is cloned: yumeri.json declares the plugin set, and the
            # launcher turns that declaration into package.json dependencies, so
            # yarn installs exactly the published packages it names. The user's
            # yumeri.json is the input and is never overwritten here, which is
            # what makes a reinstall safe for the data directory beside it.
            set -euo pipefail
            export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
            export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
            export COREPACK_NPM_REGISTRY="${'$'}{VELOCE_NPM_REGISTRY:-${npmRegistry}}"
            export YARN_NPM_REGISTRY_SERVER="${'$'}{VELOCE_NPM_REGISTRY:-${npmRegistry}}"

            TARGET="/opt/veloce-lab"
            PORT="${'$'}{1:-${config.port}}"
            KEEP_DATA="${'$'}{2:-1}"
            UPGRADE="${'$'}{3:-0}"

            mkdir -p "${'$'}{TARGET}"
            cd "${'$'}{TARGET}"

            if [ "${'$'}{KEEP_DATA}" != "1" ]; then
              echo "[Veloce Go] WARNING: removing the data directory as requested."
              rm -rf "${'$'}{TARGET}/data"
            else
              echo "[Veloce Go] Keeping ${'$'}{TARGET}/data (database, files, memories)."
            fi

            # Reinstalling replaces everything that describes the application,
            # but not the configuration or the data it points at.
            rm -rf "${'$'}{TARGET}/node_modules" "${'$'}{TARGET}/packages"
            if [ "${'$'}{UPGRADE}" = "1" ]; then
              # Dropping the lockfile is what lets `latest` resolve to newer
              # versions; a plain reinstall keeps it, so it reinstalls exactly
              # what was working before.
              echo "[Veloce Go] Upgrading: resolving the newest published versions."
              rm -f "${'$'}{TARGET}/yarn.lock"
            fi

            echo "[Veloce Go] Preparing Yarn..."
            corepack prepare yarn@4.14.1 --activate || true

            echo "[Veloce Go] Installing declared plugins (this may take a few minutes)..."
            yarn install

            touch "${'$'}{TARGET}/.veloce_deps_ready"
            echo "[Veloce Go] Veloce Lab installation completed!"
            """.trimIndent() + "\n"
        )
        applyMode(installAppScript, 0b111_101_101)

        val buildScript = File(binDir, "veloce-build.sh")
        buildScript.writeText(
            """
            #!/usr/bin/env bash
            set -euo pipefail
            export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
            export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
            export NODE_OPTIONS="${'$'}{NODE_OPTIONS:---max-old-space-size=2048}"

            cd /opt/veloce-lab
            # A deployment installs published plugin packages, so there are no
            # workspaces to build: their compiled output ships inside the
            # packages themselves. This stays as a validation step instead of a
            # no-op so a broken tree is reported here rather than at first run.
            if [ ! -d node_modules ]; then
              echo "[Veloce Go] No node_modules found; run a reinstall first." >&2
              exit 1
            fi
            echo "[Veloce Go] Verifying installed plugin packages..."
            node -e '
              const fs = require("fs");
              const cfg = JSON.parse(fs.readFileSync("yumeri.json", "utf8"));
              const missing = Object.keys(cfg.plugins || {})
                .map((key) => key.replace(/^~/, ""))
                .filter((name) => !fs.existsSync("node_modules/" + name + "/package.json"));
              if (missing.length) {
                console.error("[Veloce Go] Missing plugin packages: " + missing.join(", "));
                process.exit(1);
              }
              console.log("[Veloce Go] All declared plugins are installed.");
            '
            echo "[Veloce Go] Verification completed successfully!"
            """.trimIndent() + "\n"
        )
        applyMode(buildScript, 0b111_101_101)

        val startScript = File(binDir, "veloce-start.sh")
        startScript.writeText(
            """
            #!/usr/bin/env bash
            set -euo pipefail
            export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
            export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
            export HOME="/root"

            PORT="${'$'}{1:-${config.port}}"
            TARGET="/opt/veloce-lab"

            mkdir -p /root/workspace
            cd "${'$'}{TARGET}"

            if [ -f yumeri.json ]; then
              node -e '
                const fs = require("fs");
                const cfg = JSON.parse(fs.readFileSync("yumeri.json", "utf8"));
                cfg.core = cfg.core || {};
                cfg.core.port = Number(process.argv[1]);
                fs.writeFileSync("yumeri.json", JSON.stringify(cfg, null, 2) + "\n");
              ' "${'$'}{PORT}" || true
            fi

            echo "[Veloce Go] Starting Veloce Lab on port ${'$'}{PORT}..."
            # Always production. The plugins come from npm and ship compiled, so
            # there is no TypeScript to compile at runtime: the dev loader would
            # need @hirarijs/loader, which a published deployment does not have
            # and does not need.
            export NODE_ENV=production
            exec node node_modules/yumeri/bin.js start
            """.trimIndent() + "\n"
        )
        applyMode(startScript, 0b111_101_101)

        val updateScript = File(binDir, "veloce-update.sh")
        updateScript.writeText(
            """
            #!/usr/bin/env bash
            set -euo pipefail
            export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
            export COREPACK_ENABLE_DOWNLOAD_PROMPT=0

            # There is no checkout to pull: updating means reinstalling the
            # plugins this deployment declares at their latest published
            # versions, which is the same operation as a reinstall.
            echo "[Veloce Go] Reinstalling declared plugins at their latest versions..."
            exec /usr/local/bin/veloce-install-app.sh "${config.port}" 1 1
            """.trimIndent() + "\n"
        )
        applyMode(updateScript, 0b111_101_101)
    }

    /**
     * Materialise the files a manifest-driven install needs: `yumeri.json`
     * (from the template when absent), `package.json` with the declared plugins
     * as dependencies, and `.yarnrc.yml`.
     *
     * This runs before `yarn install` rather than inside the shell script, so
     * the plugin set comes from the app's own template and parser instead of
     * from a checked-out tree that may not exist.
     *
     * @param reinstall keep the existing `yumeri.json` and data directory.
     * @return the plugins that were declared but cannot be installed.
     */
    fun prepareDeployment(config: BootstrapConfig): List<String> {
        veloceDirInRootfs.mkdirs()

        // Yumeri 3.2+ layered configuration:
        // - `yumeri.bundle.json` is the upstream base layer, refreshed from
        //   online `scripts/yumeri.json` (or bundled fallback) on install/reinstall.
        // - `yumeri.json` is the user's COW override layer; if absent, create a
        //   clean layered config pointing at `./yumeri.bundle.json`. Existing
        //   user configs (layered or legacy flat) are preserved untouched.
        val bundleFile = File(veloceDirInRootfs, YumeriManifest.BUNDLE_FILENAME)
        YumeriManifest.writeFile(bundleFile, readBundledTemplate())

        val existing = YumeriManifest.readFile(yumeriConfigFile)
        val source = existing?.takeIf { YumeriManifest.isValid(it) }
            ?: YumeriManifest.defaultUserConfig(config.port)
        val normalised = YumeriManifest.withPort(source, config.port)
        YumeriManifest.writeFile(yumeriConfigFile, normalised)

        // Dependencies follow the effective merged manifest (base bundles +
        // user overrides, minus any `null` removals).
        val plugins = YumeriManifest.pluginsOf(normalised, baseDir = veloceDirInRootfs)
        YumeriManifest.writeFile(
            File(veloceDirInRootfs, "package.json"),
            YumeriManifest.packageJson(plugins)
        )
        YumeriManifest.writeFile(File(veloceDirInRootfs, ".yarnrc.yml"), YumeriManifest.yarnRc())

        // `packages/` is where the plugin manager drops packages it installs
        // itself; it has to exist for those installs to resolve.
        File(veloceDirInRootfs, "packages").mkdirs()

        val unavailable = YumeriManifest.unavailablePlugins(plugins)
        if (unavailable.isNotEmpty()) {
            ProotRuntimeBus.emitLog(
                "system",
                "以下插件尚未发布到 npm，已跳过安装: ${unavailable.joinToString(", ")}"
            )
        }
        return unavailable
    }

    private fun fetchOnlineTemplate(): String? {
        val urls = listOf(
            YumeriManifest.ONLINE_TEMPLATE_URL,
            YumeriManifest.ONLINE_TEMPLATE_MIRROR_URL,
        )
        for (urlStr in urls) {
            try {
                val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 10_000
                    readTimeout = 10_000
                    requestMethod = "GET"
                    setRequestProperty("Accept", "application/json, text/plain, */*")
                }
                val code = conn.responseCode
                val body = if (code in 200..299) {
                    conn.inputStream.bufferedReader().use { it.readText() }
                } else {
                    null
                }
                conn.disconnect()
                if (!body.isNullOrBlank() && YumeriManifest.isValid(body)) {
                    ProotRuntimeBus.emitLog("system", "已在线获取最新 yumeri.json 模板: $urlStr")
                    return body
                }
            } catch (_: Throwable) {
                // Try next URL or fall back to bundled template
            }
        }
        ProotRuntimeBus.emitLog("system", "在线获取 yumeri.json 模板失败，回退使用本地内置模板")
        return null
    }

    private fun readBundledTemplate(): String {
        val online = fetchOnlineTemplate()
        if (online != null) return online
        val fromAssets = try {
            context.assets.open(YumeriManifest.TEMPLATE_ASSET)
                .bufferedReader()
                .use { it.readText() }
        } catch (_: Throwable) {
            null
        }
        if (!fromAssets.isNullOrBlank() && YumeriManifest.isValid(fromAssets)) {
            return fromAssets
        }
        // A build without the asset still has to produce a working deployment,
        // and `yumeri.json` is what decides the plugin set, not package.json.
        return """
            {
              "core": { "host": "0.0.0.0", "port": ${YumeriManifest.DEFAULT_PORT}, "enableCors": true },
              "plugins": {
                "@velocelab/sqlite": { "path": "./data/veloce.db" },
                "@velocelab/dashboard": {},
                "@velocelab/settings": {},
                "@velocelab/user": {}
              }
            }
        """.trimIndent() + "\n"
    }

    /** Installed version of a package, read from the linked `node_modules` tree. */
    fun installedPluginVersion(packageName: String): String? {
        val packageJson = File(veloceDirInRootfs, "node_modules/$packageName/package.json")
        if (!packageJson.exists()) return null
        return try {
            org.json.JSONObject(packageJson.readText()).optString("version").ifBlank { null }
        } catch (_: Throwable) {
            null
        }
    }

    /** The plugin set the running deployment actually has on disk. */
    fun installedPlugins(): List<String> {
        val declared = try {
            YumeriManifest.pluginsOf(readYumeriConfig(), baseDir = veloceDirInRootfs)
        } catch (_: Throwable) {
            emptyList()
        }
        return declared.filter { installedPluginVersion(it) != null }
    }

    private fun shellQuote(arg: String): String {
        return "'${arg.replace("'", "'\\''")}'"
    }

    fun buildProotProcessBuilder(
        command: List<String>,
        workDir: String = "/root",
        bindSdcard: Boolean = false,
        useProotCompat: Boolean = false
    ): ProcessBuilder {
        ensureBaseDirectories()

        if (!useProotCompat && isTawcrootBinaryAvailable()) {
            return buildTawcrootProcessBuilder(command, workDir, bindSdcard)
        }

        if (!isProotBinaryAvailable()) {
            throw IllegalStateException(
                "未找到容器运行时二进制 (libtawcroot.so / libproot.so)。请运行 scripts/fetch_proot_libs.sh 拉取原生库后再构建 APK。"
            )
        }

        val args = mutableListOf(
            prootBinary.absolutePath,
            "--kill-on-exit",
            "--link2symlink",
            "-0",
            "-r", rootfsDir.absolutePath,
            "-w", workDir,
            "-b", "/dev",
            "-b", "/dev/urandom:/dev/random",
            "-b", "/proc",
            "-b", "/sys",
            "-b", "${File(fakeProcDir, "stat").absolutePath}:/proc/stat",
            "-b", "${File(fakeProcDir, "loadavg").absolutePath}:/proc/loadavg",
            "-b", "${File(fakeProcDir, "uptime").absolutePath}:/proc/uptime",
            "-b", "${File(fakeProcDir, "version").absolutePath}:/proc/version",
            "-b", "${File(fakeProcDir, "vmstat").absolutePath}:/proc/vmstat",
            "-b", "${File(rootfsDir, "tmp").absolutePath}:/dev/shm"
        )

        if (bindSdcard) {
            val sdcard = File("/sdcard")
            if (sdcard.exists()) {
                args.add("-b")
                args.add("/sdcard:/sdcard")
            }
        }

        args.add("/usr/bin/env")
        args.add("-i")
        args.add("HOME=/root")
        args.add("USER=root")
        args.add("TERM=xterm-256color")
        args.add("LANG=C.UTF-8")
        args.add("PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin")
        args.add("COREPACK_ENABLE_DOWNLOAD_PROMPT=0")
        args.addAll(command)

        val pb = ProcessBuilder(args)
        pb.redirectErrorStream(false)
        val env = pb.environment()
        env["PROOT_TMP_DIR"] = tmpDir.absolutePath
        env["PROOT_NO_SECCOMP"] = "1"
        env["LD_LIBRARY_PATH"] = nativeLibDir.absolutePath
        if (prootLoader.exists()) {
            env["PROOT_LOADER"] = prootLoader.absolutePath
        }
        return pb
    }

    private fun buildTawcrootProcessBuilder(
        command: List<String>,
        workDir: String,
        bindSdcard: Boolean
    ): ProcessBuilder {
        File(rootfsDir, "tmp").mkdirs()
        File(rootfsDir, "dev").mkdirs()
        File(rootfsDir, "proc").mkdirs()
        File(rootfsDir, "sys").mkdirs()
        ensureGnuCoreutilsLinks()

        val args = mutableListOf(
            tawcrootBinary.absolutePath,
            "-s",
            "-r", rootfsDir.absolutePath,
            "-b", "/dev:/dev",
            "-b", "/proc:/proc",
            "-b", "/sys:/sys"
        )

        if (bindSdcard) {
            val sdcard = File("/sdcard")
            if (sdcard.isDirectory && sdcard.canRead()) {
                File(rootfsDir, "sdcard").mkdirs()
                args.add("-b")
                args.add("/sdcard:/sdcard")
            }
        }

        // tawcroot production CLI: tawcroot [-s] -r ROOTFS [-b SRC:DST[:ro]]... -- CMD [ARGS...]
        // tawcroot does not have a -w workdir flag, so wrap with /bin/bash -lc "cd ... && exec ...".
        val quotedCmd = command.joinToString(" ") { shellQuote(it) }
        val wrappedScript = "cd ${shellQuote(workDir)} && exec $quotedCmd"
        args.add("--")
        args.add("/bin/bash")
        args.add("-lc")
        args.add(wrappedScript)

        val pb = ProcessBuilder(args)
        val guestWorkDir = File(rootfsDir, workDir.removePrefix("/"))
        val guestTmpDir = File(rootfsDir, "tmp")
        val initialCwd = if (guestWorkDir.isDirectory && !isSymlink(guestWorkDir)) {
            guestWorkDir
        } else {
            guestTmpDir
        }
        pb.directory(initialCwd)
        pb.redirectErrorStream(false)
        val env = pb.environment()
        env.clear()
        env["HOME"] = "/root"
        env["USER"] = "root"
        env["TERM"] = "xterm-256color"
        env["LANG"] = "C.UTF-8"
        env["TMPDIR"] = "/tmp"
        env["PATH"] = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
        env["COREPACK_ENABLE_DOWNLOAD_PROMPT"] = "0"
        return pb
    }

    fun buildPtyLaunchSpec(
        workDir: String = "/root/workspace",
        bindSdcard: Boolean = false,
        useProotCompat: Boolean = false
    ): PtyLaunchSpec {
        ensureBaseDirectories()
        val effectiveWorkDir = workDir.trim().ifEmpty { "/root/workspace" }
        val shellBootstrap =
            "mkdir -p ${shellQuote(effectiveWorkDir)} 2>/dev/null || true; " +
                "cd ${shellQuote(effectiveWorkDir)} 2>/dev/null || cd /root; " +
                "exec /bin/bash -l"

        if (!useProotCompat && isTawcrootBinaryAvailable()) {
            File(rootfsDir, "tmp").mkdirs()
            File(rootfsDir, "dev").mkdirs()
            File(rootfsDir, "proc").mkdirs()
            File(rootfsDir, "sys").mkdirs()
            File(rootfsDir, "root/workspace").mkdirs()
            ensureGnuCoreutilsLinks()

            val guestWorkDir = File(rootfsDir, effectiveWorkDir.removePrefix("/"))
            if (effectiveWorkDir.startsWith("/root") && !isSymlink(guestWorkDir)) {
                guestWorkDir.mkdirs()
            }
            val guestTmpDir = File(rootfsDir, "tmp")
            val hostCwd = if (guestWorkDir.isDirectory && !isSymlink(guestWorkDir)) {
                guestWorkDir.absolutePath
            } else {
                guestTmpDir.absolutePath
            }

            // Do NOT pass -s to tawcroot here: PtyNative.spawnPty already calls setsid() + TIOCSCTTY.
            val args = mutableListOf(
                tawcrootBinary.absolutePath,
                "-r", rootfsDir.absolutePath,
                "-b", "/dev:/dev",
                "-b", "/proc:/proc",
                "-b", "/sys:/sys"
            )
            if (bindSdcard) {
                val sdcard = File("/sdcard")
                if (sdcard.isDirectory && sdcard.canRead()) {
                    File(rootfsDir, "sdcard").mkdirs()
                    args.add("-b")
                    args.add("/sdcard:/sdcard")
                }
            }
            args.addAll(listOf("--", "/bin/bash", "-lc", shellBootstrap))

            val env = listOf(
                "HOME=/root",
                "USER=root",
                "SHELL=/bin/bash",
                "TERM=xterm-256color",
                "COLORTERM=truecolor",
                "LANG=C.UTF-8",
                "TMPDIR=/tmp",
                "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
                "COREPACK_ENABLE_DOWNLOAD_PROMPT=0"
            )
            return PtyLaunchSpec(
                executable = tawcrootBinary.absolutePath,
                args = args,
                env = env,
                hostCwd = hostCwd
            )
        }

        if (!isProotBinaryAvailable()) {
            throw IllegalStateException(
                "未找到容器运行时二进制 (libtawcroot.so / libproot.so)。"
            )
        }

        ensureGnuCoreutilsLinks()
        val args = mutableListOf(
            prootBinary.absolutePath,
            "--kill-on-exit",
            "--link2symlink",
            "-0",
            "-r", rootfsDir.absolutePath,
            "-w", "/root",
            "-b", "/dev",
            "-b", "/dev/urandom:/dev/random",
            "-b", "/proc",
            "-b", "/sys",
            "-b", "${File(fakeProcDir, "stat").absolutePath}:/proc/stat",
            "-b", "${File(fakeProcDir, "loadavg").absolutePath}:/proc/loadavg",
            "-b", "${File(fakeProcDir, "uptime").absolutePath}:/proc/uptime",
            "-b", "${File(fakeProcDir, "version").absolutePath}:/proc/version",
            "-b", "${File(fakeProcDir, "vmstat").absolutePath}:/proc/vmstat",
            "-b", "${File(rootfsDir, "tmp").absolutePath}:/dev/shm"
        )
        if (bindSdcard) {
            val sdcard = File("/sdcard")
            if (sdcard.exists()) {
                args.add("-b")
                args.add("/sdcard:/sdcard")
            }
        }
        args.addAll(
            listOf(
                "/usr/bin/env",
                "-i",
                "HOME=/root",
                "USER=root",
                "SHELL=/bin/bash",
                "TERM=xterm-256color",
                "COLORTERM=truecolor",
                "LANG=C.UTF-8",
                "TMPDIR=/tmp",
                "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
                "COREPACK_ENABLE_DOWNLOAD_PROMPT=0",
                "/bin/bash",
                "-lc",
                shellBootstrap
            )
        )

        val env = mutableListOf(
            "PROOT_TMP_DIR=${tmpDir.absolutePath}",
            "PROOT_NO_SECCOMP=1",
            "LD_LIBRARY_PATH=${nativeLibDir.absolutePath}"
        )
        if (prootLoader.exists()) {
            env.add("PROOT_LOADER=${prootLoader.absolutePath}")
        }
        return PtyLaunchSpec(
            executable = prootBinary.absolutePath,
            args = args,
            env = env,
            hostCwd = tmpDir.absolutePath
        )
    }

    fun calculateDiskUsageBytes(): Long {
        if (!rootDir.exists()) return 0L
        var total = 0L
        val stack = ArrayDeque<File>()
        stack.add(rootDir)
        while (stack.isNotEmpty()) {
            val current = stack.removeLast()
            if (isSymlink(current)) continue
            if (current.isDirectory) {
                current.listFiles()?.forEach { stack.add(it) }
            } else {
                total += current.length()
            }
        }
        return total
    }

    fun readYumeriConfig(): String {
        return if (yumeriConfigFile.exists()) {
            yumeriConfigFile.readText()
        } else {
            ""
        }
    }

    fun writeYumeriConfig(content: String) {
        yumeriConfigFile.parentFile?.mkdirs()
        yumeriConfigFile.writeText(content)
    }

    fun resetEnvironment() {
        rootDir.deleteRecursively()
        cacheDir.deleteRecursively()
    }
}
