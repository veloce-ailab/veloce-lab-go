package com.velocelab.go

import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentHashMap

/**
 * One entry the plugin-update check reports back to the app.
 *
 * The shape matches what the web console's `/api/user/update-checker/check`
 * returns so both surfaces can present the same information: the version that
 * is installed, the newest one the registry advertises, and whether the
 * registry could be reached at all.
 */
data class PluginUpdateInfo(
    val name: String,
    val installedVersion: String,
    val availableVersion: String,
    val versions: List<String>,
    val registryAvailable: Boolean,
    val packageFound: Boolean,
    val pinnedVersion: String? = null
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "name" to name,
        "currentVersion" to installedVersion,
        "availableVersion" to availableVersion,
        "versions" to versions,
        "registryAvailable" to registryAvailable,
        "packageFound" to packageFound,
        "fixedVersion" to pinnedVersion,
        "hasUpdate" to hasUpdate
    )

    val hasUpdate: Boolean
        get() = packageFound &&
            availableVersion.isNotEmpty() &&
            installedVersion.isNotEmpty() &&
            compareVersions(availableVersion, installedVersion) > 0
}

/**
 * Compares dotted versions the way the update checker needs: numerically where
 * both sides are numbers, and with a prerelease always ranking below its
 * release (`1.2.0-rc.1 < 1.2.0`).
 */
fun compareVersions(left: String, right: String): Int {
    fun split(value: String): Pair<List<String>, List<String>> {
        val withoutBuild = value.trim().removePrefix("v").substringBefore("+")
        val parts = withoutBuild.split("-", limit = 2)
        val core = parts[0].split(".").filter { it.isNotEmpty() }
        val pre = if (parts.size > 1) parts[1].split(".").filter { it.isNotEmpty() } else emptyList()
        return core to pre
    }

    val (leftCore, leftPre) = split(left)
    val (rightCore, rightPre) = split(right)
    val length = maxOf(leftCore.size, rightCore.size)
    for (index in 0 until length) {
        val leftPart = leftCore.getOrNull(index)?.toIntOrNull()
        val rightPart = rightCore.getOrNull(index)?.toIntOrNull()
        if (leftPart != null && rightPart != null) {
            if (leftPart != rightPart) return leftPart.compareTo(rightPart)
        } else {
            // A non-numeric segment compares lexicographically; this only
            // happens for unusual tags, and a stable answer beats an exception.
            val result = (leftCore.getOrNull(index) ?: "").compareTo(rightCore.getOrNull(index) ?: "")
            if (result != 0) return result
        }
    }
    // Same core version: a release outranks any prerelease of it.
    if (leftPre.isEmpty() && rightPre.isNotEmpty()) return 1
    if (leftPre.isNotEmpty() && rightPre.isEmpty()) return -1
    for (index in 0 until maxOf(leftPre.size, rightPre.size)) {
        val leftPart = leftPre.getOrNull(index) ?: return -1
        val rightPart = rightPre.getOrNull(index) ?: return 1
        val leftNumber = leftPart.toIntOrNull()
        val rightNumber = rightPart.toIntOrNull()
        val result = if (leftNumber != null && rightNumber != null) {
            leftNumber.compareTo(rightNumber)
        } else {
            leftPart.compareTo(rightPart)
        }
        if (result != 0) return result
    }
    return 0
}

/**
 * Reads the published versions of the plugin packages a deployment declares.
 *
 * The settings plugin already answers this on the server, but that route only
 * exists once the backend is running — and the update check is exactly what a
 * user needs when the backend is broken. Querying the registry from the app
 * keeps the check independent of the instance it is checking.
 */
object PluginUpdateChecker {

    const val DEFAULT_REGISTRY = "https://registry.npmjs.org"

    private const val CONNECT_TIMEOUT_MS = 10_000
    private const val READ_TIMEOUT_MS = 15_000

    /** Package name -> latest version, cached for the lifetime of the process. */
    private val versionCache = ConcurrentHashMap<String, List<String>>()

    fun clearCache() = versionCache.clear()

    fun check(
        plugins: List<String>,
        installedVersion: (String) -> String?,
        registry: String? = null,
        maxVersions: Int = 40
    ): List<Map<String, Any?>> {
        val base = (registry?.takeIf { it.isNotBlank() } ?: DEFAULT_REGISTRY).trimEnd('/')
        return plugins.distinct().map { name ->
            val installed = installedVersion(name).orEmpty()
            val versions = try {
                fetchVersions(base, name, maxVersions)
            } catch (_: Throwable) {
                null
            }
            PluginUpdateInfo(
                name = name,
                installedVersion = installed,
                availableVersion = versions?.firstOrNull().orEmpty(),
                versions = versions.orEmpty(),
                registryAvailable = versions != null,
                packageFound = versions != null && versions.isNotEmpty()
            ).toMap()
        }
    }

    /** Newest-first list of published versions, or null when unreachable. */
    private fun fetchVersions(
        registry: String,
        packageName: String,
        maxVersions: Int
    ): List<String>? {
        val key = cacheKey(registry, packageName)
        versionCache[key]?.let { return it }
        val encoded = packageName.replace("/", "%2F")
        val connection = (URL("$registry/$encoded").openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = CONNECT_TIMEOUT_MS
            readTimeout = READ_TIMEOUT_MS
            setRequestProperty("Accept", "application/json")
            setRequestProperty("User-Agent", "VeloceLabGo/0.1 (Android)")
        }
        try {
            val code = connection.responseCode
            if (code == 404) {
                // Reachable registry, missing package: a real answer, not an
                // outage, so the caller can say "not published yet".
                val empty = emptyList<String>()
                versionCache[key] = empty
                return empty
            }
            if (code !in 200..299) return null
            val body = connection.inputStream.bufferedReader().use { it.readText() }
            val root = JSONObject(body)
            val versions = root.optJSONObject("versions") ?: return emptyList()
            val tags = root.optJSONObject("dist-tags")
            val latest = tags?.optString("latest").orEmpty()

            val all = buildList {
                if (latest.isNotEmpty()) add(latest)
                for (key in versions.keys()) {
                    if (key !in this) add(key)
                }
            }.sortedWith { a, b -> compareVersions(b, a) }

            val trimmed = all.take(maxVersions)
            versionCache[key] = trimmed
            return trimmed
        } finally {
            connection.disconnect()
        }
    }

    /** Cache key that includes the registry, so switching mirrors re-queries. */
    private fun cacheKey(registry: String, name: String) = "$registry::$name"

    /** Convenience for callers that already have the deployment directory. */
    fun installedPluginsFrom(directory: File): List<String> {
        val config = File(directory, "yumeri.json")
        if (!config.exists()) return emptyList()
        return try {
            YumeriManifest.pluginsOf(config.readText())
        } catch (_: Throwable) {
            emptyList()
        }
    }
}