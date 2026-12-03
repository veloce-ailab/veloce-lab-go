package com.velocelab.go

import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * The deployment's configuration file is the single source of truth for what an
 * installation contains: the plugin keys under `plugins` decide which packages
 * are installed, and `core.port` decides where it listens.
 *
 * This is why installing no longer clones the repository. A clone pinned the
 * package versions to whatever that checkout happened to contain, and updating
 * meant merging upstream changes into a tree the user had already configured.
 * Declaring the plugin set here instead lets `yarn install` bring in exactly
 * those packages at their registry versions, which is also how the web
 * console's own plugin manager installs them.
 */
object YumeriManifest {

    /** Template bundled with the app, used when no configuration exists yet. */
    const val TEMPLATE_ASSET = "yumeri.template.json"
    const val BUNDLE_FILENAME = "yumeri.bundle.json"
    const val ONLINE_TEMPLATE_URL =
        "https://raw.githubusercontent.com/veloce-ailab/veloce-lab/main/scripts/yumeri.json"
    const val ONLINE_TEMPLATE_MIRROR_URL =
        "https://cdn.jsdelivr.net/gh/veloce-ailab/veloce-lab@main/scripts/yumeri.json"

    const val DEFAULT_PORT = 3000

    /**
     * Packages a deployment needs before it can answer a request at all. They
     * are also what the settings page itself is built from, so a deployment
     * without them cannot repair itself from inside the app.
     */
    val CORE_PLUGINS = listOf(
        "@velocelab/sqlite",
        "@velocelab/dashboard",
        "@velocelab/settings",
        "@velocelab/user",
    )

    /**
     * Packages the registry does not serve. Keeping one in the manifest fails
     * the whole `yarn install`, so they are skipped and reported instead.
     */
    val UNPUBLISHED = emptySet<String>()

    /**
     * Default user-level `yumeri.json` for Yumeri 3.2+ layered configuration:
     * references `./yumeri.bundle.json` as the base layer and stores user
     * overrides in `core` and `plugins` (COW model).
     */
    fun defaultUserConfig(port: Int): String {
        val root = JSONObject()
        root.put("bundles", JSONArray(listOf("./$BUNDLE_FILENAME")))
        val core = JSONObject()
        core.put("host", "0.0.0.0")
        core.put("port", port)
        core.put("enableCors", true)
        root.put("core", core)
        root.put("plugins", JSONObject())
        return root.toString(2) + "\n"
    }

    /**
     * Parse a configuration document (supporting both Yumeri 3.2+ layered
     * `bundles` + `{ module, enabled, config }` / `null` removal AND legacy
     * flat `~name` configs) and return the effective plugin package names.
     */
    fun pluginsOf(json: String, baseDir: File? = null): List<String> {
        val effective = LinkedHashMap<String, String>()
        val visited = HashSet<String>()

        fun collect(rawJson: String, dir: File?) {
            val root = try {
                JSONObject(rawJson)
            } catch (_: Throwable) {
                return
            }
            val bundles = root.optJSONArray("bundles")
            if (bundles != null && dir != null) {
                for (i in 0 until bundles.length()) {
                    val rel = bundles.optString(i).trim()
                    if (rel.isEmpty()) continue
                    val target = File(dir, rel).canonicalFile
                    if (target.exists() && visited.add(target.path)) {
                        val content = readFile(target)
                        if (!content.isNullOrBlank()) {
                            collect(content, target.parentFile)
                        }
                    }
                }
            }
            val plugins = root.optJSONObject("plugins") ?: return
            for (key in plugins.keys()) {
                val cleanKey = key.removePrefix("~").trim()
                if (cleanKey.isEmpty()) continue
                if (plugins.isNull(key)) {
                    effective.remove(cleanKey)
                    continue
                }
                val entry = plugins.optJSONObject(key)
                val moduleName = entry?.optString("module")?.trim().orEmpty()
                val pkgName = if (moduleName.isNotEmpty()) moduleName else cleanKey
                effective[cleanKey] = pkgName
            }
        }

        collect(json, baseDir)
        return effective.values.distinct()
    }

    fun portOf(json: String): Int {
        val root = JSONObject(json)
        val core = root.optJSONObject("core") ?: return DEFAULT_PORT
        val port = core.optInt("port", DEFAULT_PORT)
        return if (port in 1024..65535) port else DEFAULT_PORT
    }

    /** Rewrite `core.port`, leaving every other value untouched. */
    fun withPort(json: String, port: Int): String {
        val root = JSONObject(json)
        val core = root.optJSONObject("core") ?: JSONObject().also { root.put("core", it) }
        core.put("port", port)
        return root.toString(2) + "\n"
    }

    fun isValid(json: String): Boolean = try {
        JSONObject(json)
        true
    } catch (_: Throwable) {
        false
    }

    /**
     * The `package.json` a deployment runs on.
     *
     * No `workspaces` field: this directory installs plugin packages, it is not
     * a monorepo. Yarn 4 removed `yarn add -W`, so a plain `yarn add` at the
     * root is what the plugin manager's install uses, and that is what this
     * shape has to accept.
     */
    fun packageJson(plugins: List<String>): String {
        val root = JSONObject()
        root.put("name", "veloce-lab-deployment")
        root.put("private", true)
        root.put("type", "module")
        root.put("packageManager", "yarn@4.14.1")

        val dependencies = JSONObject()
        dependencies.put("yumeri", "^3.2.1")
        for (plugin in plugins) {
            if (plugin in UNPUBLISHED) continue
            // `latest` is what "newest published" means for these 0.x packages,
            // where a caret range would only permit patch updates. The versions
            // actually installed are pinned by yarn.lock: a plain reinstall
            // keeps it (so it rebuilds the same tree), and only an upgrade
            // drops it.
            dependencies.put(plugin, "latest")
        }
        root.put("dependencies", dependencies)
        return root.toString(2) + "\n"
    }

    /**
     * Plugin keys a manifest declares that the published set cannot provide.
     * Returning them separately lets the installer keep the deployment's own
     * configuration intact while still producing a tree that resolves.
     */
    fun unavailablePlugins(plugins: List<String>): List<String> =
        plugins.filter { it in UNPUBLISHED }

    /** A `.yarnrc.yml` that installs real directories and compiles native modules. */
    fun yarnRc(): String = buildString {
        appendLine("nodeLinker: node-modules")
        // Without this, Yarn skips install scripts and node-pty — which the
        // terminal and connector plugins load — has no compiled binding.
        appendLine("enableScripts: true")
    }

    /** Keep a declaration list in sync with the file it describes. */
    fun declaredPluginsArray(plugins: List<String>): String =
        JSONArray(plugins.filter { it !in UNPUBLISHED }).toString(2)

    fun readFile(file: File): String? =
        if (file.exists() && file.length() > 0) file.readText() else null

    fun writeFile(file: File, content: String) {
        file.parentFile?.mkdirs()
        file.writeText(content)
    }
}
