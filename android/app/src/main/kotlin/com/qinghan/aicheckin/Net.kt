package com.qinghan.aicheckin

import android.util.Base64
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.nio.charset.StandardCharsets

data class Reply(
    val status: Int,
    val data: JSONObject,
    val rawText: String = "",
) {
    val code: Int get() = data.optInt("code", status)
    val msg: String
        get() {
            val m = data.optString("msg").ifBlank {
                data.optString("message").ifBlank { data.optString("hint") }
            }
            val s = m.ifBlank { rawText.replace(Regex("\\s+"), " ").trim() }.ifBlank { "HTTP $status" }
            return s.take(140)
        }
}

object Net {
    private val workbuddyCnHosts = setOf(
        "www.workbuddy.cn",
        "www.codebuddy.cn",
        "copilot.tencent.com",
    )

    private const val WORKBUDDY_INTL_HOST = "www.workbuddy.ai"

    private val allowedHosts = setOf(
        "www.workbuddy.cn",
        "www.codebuddy.cn",
        "copilot.tencent.com",
        "www.workbuddy.ai",
        "openapi.qoder.com.cn",
        "api.trae.cn",
        "lingxi.wps.cn",
        "xiaohuanxiong.com",
        "lobsterai-server.youdao.com",
    )

    private const val MAX_BYTES = 300_000

    fun normalizeWorkbuddyHost(host: String, intl: Boolean = false): String {
        if (intl) return WORKBUDDY_INTL_HOST
        val h = host.trim().lowercase()
        return if (h in workbuddyCnHosts) h else "www.workbuddy.cn"
    }

    /** 校验并提取合法自定义 HTTPS 主机名（拒绝 localhost、IP 和 http://）。 */
    fun normalizeCustomHttpsHost(raw: String): String? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        val candidate = if (trimmed.contains("://")) trimmed else "https://$trimmed"
        val uri = try {
            URI(candidate)
        } catch (_: Exception) {
            return null
        }
        if (uri.scheme?.lowercase() != "https") return null
        val host = uri.host?.trim()?.lowercase() ?: return null
        if (host.isEmpty() || !host.contains('.')) return null
        if (host == "localhost" || host.endsWith(".local")) return null
        if (Regex("^\\d{1,3}(\\.\\d{1,3}){3}$").matches(host)) return null
        return host
    }

    fun send(
        url: String,
        method: String = "GET",
        headers: Map<String, String> = emptyMap(),
        body: String = "{}",
        allowedCustomHost: String? = null,
    ): Reply {
        val u = URL(url)
        require(u.protocol == "https") { "只允许 HTTPS 请求" }
        val host = u.host.lowercase()
        val custom = allowedCustomHost?.trim()?.lowercase()
        require(host in allowedHosts || (!custom.isNullOrEmpty() && host == custom)) {
            "非允许的服务端：${u.host}"
        }
        val conn = (u.openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 12_000
            readTimeout = 12_000
            instanceFollowRedirects = false
            setRequestProperty("Accept", "application/json")
            headers.forEach { (k, v) -> setRequestProperty(k, v) }
            if (method == "POST") {
                doOutput = true
                setRequestProperty("Content-Type", "application/json; charset=utf-8")
                outputStream.use { it.write(body.toByteArray(StandardCharsets.UTF_8)) }
            }
        }
        return try {
            val status = conn.responseCode
            val stream = if (status >= 400) conn.errorStream else conn.inputStream
            val bytes = stream?.use { it.readBytes() } ?: ByteArray(0)
            val text = String(bytes.copyOf(minOf(bytes.size, MAX_BYTES)), StandardCharsets.UTF_8)
            val json = try {
                JSONObject(text)
            } catch (_: Exception) {
                JSONObject()
            }
            Reply(status, json, if (json.length() == 0) text else "")
        } finally {
            conn.disconnect()
        }
    }

    fun jwtClaims(jwt: String): JSONObject = try {
        val parts = jwt.split(".")
        if (parts.size < 2) JSONObject()
        else {
            val pad = "=".repeat((4 - parts[1].length % 4) % 4)
            JSONObject(String(Base64.decode(parts[1] + pad, Base64.URL_SAFE), StandardCharsets.UTF_8))
        }
    } catch (_: Exception) {
        JSONObject()
    }

    fun jwtSub(jwt: String): String {
        val claims = jwtClaims(jwt)
        val dataId = claims.optJSONObject("data")?.optString("id", "").orEmpty()
        return dataId.ifBlank { claims.optString("sub", "") }
    }

    fun jwtExpMs(jwt: String): Long {
        val exp = jwtClaims(jwt).optLong("exp", 0L)
        return if (exp > 0L) exp * 1000L else 0L
    }

    private fun wbProductCode(host: String, intl: Boolean): String =
        if (!intl && host.lowercase().contains("copilot.tencent.com")) "codebuddy" else "workbuddy"

    private fun wbUserAgent(host: String, intl: Boolean): String = when {
        intl -> "WorkBuddy/5.5.2 WorkBuddy AI/5.5.2 CLI/5.5.2"
        host.lowercase().contains("copilot.tencent.com") -> "CodeBuddyIDE/1.106.1"
        else -> "WorkBuddy/5.5.2 CLI/5.5.2"
    }

    fun wbHeaders(token: String, host: String, uid: String, intl: Boolean = false): Map<String, String> =
        buildMap {
            put("Authorization", "Bearer $token")
            if (uid.isNotBlank()) put("X-User-Id", uid)
            put("X-Domain", host)
            put("X-Product", "SaaS")
            put("X-Product-Code", wbProductCode(host, intl))
            put("User-Agent", wbUserAgent(host, intl))
        }

    fun qHeaders(token: String): Map<String, String> = mapOf(
        "Authorization" to "Bearer $token",
        "User-Agent" to "Qoder",
        "Cosy-ClientType" to "10",
        "Cosy-Version" to "0.3.3",
        "Cosy-MachineOS" to "android",
    )

    fun traeHeaders(token: String, deviceId: String, requestId: String): Map<String, String> {
        val clean = token.trim().replaceFirst(Regex("^(Cloud-IDE-JWT|Bearer)\\s+", RegexOption.IGNORE_CASE), "")
        return buildMap {
            put("Authorization", "Cloud-IDE-JWT $clean")
            put("User-Agent", "VSCode 1.107.1 (TRAE SOLO CN)")
            put("x-user-region", "CN")
            put("package-type", "stable_cn")
            put("x-lscbd-aid", "787976")
            put("x-lscbd-platform", "windows")
            put("app-version", "0.1.51")
            put("Accept", "*/*")
            if (requestId.isNotEmpty()) put("x-request-id", requestId)
            put("x-device-brand", "To be filled by O.E.M.")
            put("x-device-type", "windows")
            put("x-lgw-req-sdk-type", "3")
            if (deviceId.isNotEmpty()) put("x-device-id", deviceId)
        }
    }

    fun lingxiHeaders(rawSid: String): Map<String, String> {
        val trimmed = rawSid.trim()
        val match = Regex("(?:^|;\\s*)wps_sid=([^;]+)").find(trimmed)
        val sid = match?.groupValues?.get(1)?.trim() ?: trimmed
        return mapOf(
            "Accept" to "application/json",
            "Referer" to "https://lingxi.wps.cn/",
            "Cookie" to "wps_sid=$sid",
            "User-Agent" to "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) WPSLingxi/1.3.31 Chrome/120.0.0.0 Safari/537.36",
        )
    }

    private fun extractXhxToken(rawInput: String): String {
        val trimmed = rawInput.trim()
        if (!trimmed.contains('=')) return trimmed
        val parts = trimmed.split(Regex(";\\s*"))
        for (part in parts) {
            val idx = part.indexOf('=')
            if (idx <= 0) continue
            if (part.substring(0, idx).trim() == "xhx_token") {
                return part.substring(idx + 1).trim()
            }
        }
        for (part in parts) {
            val idx = part.indexOf('=')
            if (idx <= 0) continue
            if (part.substring(0, idx).trim().endsWith("raccoon_token")) {
                return part.substring(idx + 1).trim()
            }
        }
        return ""
    }

    fun xhxHeaders(rawCred: String, deviceId: String, orgCode: String): Map<String, String> {
        val trimmed = rawCred.trim()
        val isCookie = trimmed.contains('=')
        val token = extractXhxToken(trimmed)
        val cookie = if (isCookie) trimmed else "xhx_token=$trimmed"
        return buildMap {
            put("Accept", "application/json")
            put("Referer", "https://xiaohuanxiong.com/work/home")
            put("Cookie", cookie)
            if (token.isNotEmpty()) put("Authorization", "Bearer $token")
            put("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
            if (deviceId.isNotEmpty()) {
                put("x-client-platform", "win32")
                put("x-client-version", "1.0.0")
                put("x-client-device-id", deviceId)
                put("x-raccoon-language", "zh")
            }
            if (orgCode.isNotEmpty()) put("x-org-code", orgCode)
        }
    }

    fun lobsteraiHeaders(token: String = ""): Map<String, String> = buildMap {
        put("Accept", "application/json")
        put("Cache-Control", "no-store")
        if (token.isNotEmpty()) put("Authorization", "Bearer $token")
    }

    fun newApiHeaders(credential: String, apiUser: String): Map<String, String> {
        val trimmed = credential.trim()
        val isCookie = trimmed.contains('=')
        return buildMap {
            put("Accept", "application/json")
            put("X-Requested-With", "XMLHttpRequest")
            if (isCookie) {
                put("Cookie", trimmed)
            } else {
                val auth = if (trimmed.lowercase().startsWith("bearer ")) trimmed else "Bearer $trimmed"
                put("Authorization", auth)
            }
            if (apiUser.isNotEmpty()) put("New-Api-User", apiUser)
        }
    }
}
