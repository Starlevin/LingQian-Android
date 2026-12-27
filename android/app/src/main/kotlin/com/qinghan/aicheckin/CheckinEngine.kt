package com.qinghan.aicheckin

import android.content.Context
import org.json.JSONObject
import java.net.URLEncoder
import java.security.MessageDigest
import java.security.SecureRandom
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * 后台 JobScheduler 与 Dart 端同源的多平台签到引擎（支持全部 8 个 AI 平台）。
 */
object CheckinEngine {
    private val random = SecureRandom()

    private fun day(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply {
        timeZone = TimeZone.getTimeZone("Asia/Shanghai")
    }.format(Date())

    fun runAll(ctx: Context, skipDone: Boolean = true): List<String> {
        val vault = Vault(ctx)
        val today = day()
        val out = mutableListOf<String>()
        for (a in vault.accounts()) {
            val done = a.lastDay == today &&
                (a.lastState.startsWith("已领取") || a.lastState.startsWith("已签到"))
            if (skipDone && done) continue
            val m = runOne(ctx, a)
            out.add("${a.name}: $m")
        }
        if (out.isEmpty()) vault.log("当前无需重复签到")
        return out
    }

    fun runOne(ctx: Context, a: SignAccount): String {
        val vault = Vault(ctx)
        val result = try {
            when (a.provider) {
                "workbuddy" -> workbuddy(a, intl = false)
                "workbuddy-intl" -> workbuddy(a, intl = true)
                "qoder-cn" -> qoder(a)
                "trae-cn" -> trae(a)
                "wps-lingxi" -> lingxi(a)
                "xiaohuanxiong" -> xiaohuanxiong(a)
                "lobsterai" -> lobsterai(a)
                "newapi" -> newApi(a)
                else -> "不支持此平台"
            }
        } catch (e: Exception) {
            "失败：${(e.message ?: "网络或接口错误").take(90)}"
        }
        a.lastDay = day()
        a.lastState = result
        vault.put(a)
        vault.log("${a.provider} / ${a.name.take(24)} / $result")
        return result
    }

    private fun refreshWorkbuddy(a: SignAccount, intl: Boolean) {
        if (a.refreshToken.isBlank()) throw Exception("凭据过期，需重新登录")
        val host = Net.normalizeWorkbuddyHost(a.host, intl)
        val productCode = if (!intl && host.contains("copilot.tencent.com")) "codebuddy" else "workbuddy"
        val ua = when {
            intl -> "WorkBuddy/5.5.2 WorkBuddy AI/5.5.2 CLI/5.5.2"
            host.contains("copilot.tencent.com") -> "CodeBuddyIDE/1.106.1"
            else -> "WorkBuddy/5.5.2 CLI/5.5.2"
        }
        val h = buildMap {
            if (a.token.isNotBlank()) put("Authorization", "Bearer ${a.token}")
            put("X-Refresh-Token", a.refreshToken)
            put("X-Auth-Refresh-Source", "ide-main")
            put("X-Domain", host)
            put("X-Product", "SaaS")
            put("X-Product-Code", productCode)
            put("User-Agent", ua)
            put("X-Requested-With", "XMLHttpRequest")
        }
        val r = Net.send("https://$host/v2/plugin/auth/token/refresh", "POST", h)
        val obj = r.data.optJSONObject("data")
        if (r.status != 200 || r.code != 0 || obj == null || obj.optString("accessToken").isBlank()) {
            throw Exception("续期失败，需重新授权")
        }
        a.token = obj.optString("accessToken")
        a.refreshToken = obj.optString("refreshToken", a.refreshToken)
        val expiresIn = obj.optLong("expiresIn", 0L)
        a.expiresAt = if (expiresIn > 0L) System.currentTimeMillis() + expiresIn * 1000L else Net.jwtExpMs(a.token)
        a.uid = Net.jwtSub(a.token).ifBlank { a.uid }
    }

    private fun wbRequest(a: SignAccount, path: String, intl: Boolean): Reply {
        val host = Net.normalizeWorkbuddyHost(a.host, intl)
        return Net.send("https://$host$path", "POST", Net.wbHeaders(a.token, host, a.uid, intl))
    }

    private fun workbuddy(a: SignAccount, intl: Boolean): String {
        if (a.expiresAt in 1..(System.currentTimeMillis() + 60_000)) {
            refreshWorkbuddy(a, intl)
        }
        var st = wbRequest(a, "/v2/billing/meter/checkin-activity-status", intl)
        if (st.status == 401) {
            refreshWorkbuddy(a, intl)
            st = wbRequest(a, "/v2/billing/meter/checkin-activity-status", intl)
        }
        if (st.status == 401 || st.status == 403) return "授权已失效，请重新登录"
        val sd = if (st.status == 200 && st.code == 0) st.data.optJSONObject("data") else null
        if (sd?.optBoolean("today_checked_in") == true || sd?.optBoolean("checked_in") == true) {
            return "已签到（今日已领取）"
        }
        val res = wbRequest(a, "/v2/billing/meter/daily-checkin", intl)
        val code = res.data.optInt("code", -1)
        if (res.status in 200..299 && (code == 0 || code == -1)) {
            val ds = res.data.optJSONObject("data")
            val credit = ds?.optInt("credit", ds.optInt("today_credit", 0)) ?: 0
            return "已领取" + (if (credit > 0) " +$credit Credits" else "（金额待官方核实）")
        }
        val msg = res.data.optString("msg", res.data.optString("message"))
        if (code == 10001 || code == 1001 || msg.contains("已签到") || msg.contains("已领取")) {
            return "已签到（今日已领取）"
        }
        if (code == 1002) return "当前账号暂无签到资格"
        if (code == 1003) return "签到活动已结束"
        return "失败：HTTP ${res.status} code $code"
    }

    private fun qoder(a: SignAccount): String {
        if (a.expiresAt > 0 && a.expiresAt < System.currentTimeMillis()) return "授权已过期，需重新登录"
        val base = "https://openapi.qoder.com.cn"
        val h = Net.qHeaders(a.token)
        val list = Net.send("$base/sash/api/v1/me/campaigns?clientType=10", "GET", h)
        if (list.status == 401 || list.status == 403) return "授权已失效，请重新登录"
        if (list.status != 200) return "失败：活动列表 HTTP ${list.status}"
        val arr = list.data.optJSONArray("campaigns") ?: return "失败：活动列表格式变化"
        a.uid = list.data.optString("uid", a.uid)
        var count = 0
        var hasClaim = false
        var total = 0
        var failed = 0
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            if (item.optString("actionType") != "CLAIM_BENEFIT") continue
            hasClaim = true
            if (item.optString("claimStatus") != "CLAIMABLE") continue
            val id = item.optString("campaignId")
            if (id.isBlank()) continue
            val r = Net.send("$base/sash/api/v1/me/campaigns/${URLEncoder.encode(id, "UTF-8")}/claim", "POST", h)
            if (r.status in 200..299) {
                count++
                val amount = r.data.optJSONObject("benefit")?.optInt(
                    "amount",
                    item.optJSONObject("benefit")?.optInt("amount", 0) ?: 0,
                ) ?: 0
                total += amount
            } else {
                failed++
            }
        }
        if (count > 0) {
            val creditPart = if (total > 0) "，+$total Credits" else "（金额待核实）"
            val failPart = if (failed > 0) "，${failed}项失败" else ""
            return "已领取 $count 项$creditPart$failPart"
        }
        if (failed > 0) return "失败：$failed 项领取失败"
        return if (hasClaim) "已签到（当前活动已领取）" else "无可领取的活动（并非已签到）"
    }

    private fun trae(a: SignAccount): String {
        val deviceId = a.extraString("deviceId")
        val st = Net.send(
            "https://api.trae.cn/trae/api/v2/ug/checkin_credits/status",
            "POST",
            Net.traeHeaders(a.token, deviceId, hexId(32)),
        )
        if (st.status == 401 || st.status == 403) return "授权已失效，请更新 Token"
        if (st.status != 200) return "失败：状态查询 HTTP ${st.status}"
        if (st.data.has("code") && st.data.optInt("code", 0) != 0) return "失败：${st.msg}"
        val d = st.data.optJSONObject("data") ?: st.data
        val credits = d.optInt("credits", 0) + d.optInt("extra_credits", 0)
        if (d.optBoolean("checked_in", false)) return "已签到（今日已领取）"

        val claim = Net.send(
            "https://api.trae.cn/trae/api/v2/ug/checkin_credits/claim",
            "POST",
            Net.traeHeaders(a.token, deviceId, hexId(32)),
        )
        if (claim.status == 401 || claim.status == 403) return "授权已失效，请更新 Token"
        if (claim.status in 200..299 && (!claim.data.has("code") || claim.data.optInt("code", 0) == 0)) {
            return if (credits > 0) "已领取 +$credits 积分" else "已领取（金额待核实）"
        }
        return "失败：${claim.msg}"
    }

    private fun lingxi(a: SignAccount): String {
        val h = Net.lingxiHeaders(a.token)
        val list = Net.send("https://lingxi.wps.cn/api/public/v1/tasks", "GET", h)
        if (list.status == 401 || list.status == 403) return "wps_sid 已失效，请重新录入"
        if (list.status != 200) return "失败：任务列表 HTTP ${list.status}"
        val resFlag = list.data.optString("result", "")
        if (resFlag.isNotEmpty() && resFlag != "ok") return "失败：${list.msg}"
        val tasks = list.data.optJSONObject("data")?.optJSONArray("tasks")
            ?: return "失败：未找到每日签到任务"
        var daily: JSONObject? = null
        for (i in 0 until tasks.length()) {
            val item = tasks.optJSONObject(i) ?: continue
            if (item.optString("task_key") == "daily_check_in") {
                daily = item
                break
            }
        }
        if (daily == null) return "失败：未找到每日签到任务"
        val extra = daily.optJSONObject("extra") ?: JSONObject()
        val todayDay = extra.optInt("today_day", -1)
        val days = extra.optJSONArray("check_in_days")
        var status = daily.optString("status", "")
        var todayReward = 0
        if (days != null) {
            for (i in 0 until days.length()) {
                val d = days.optJSONObject(i) ?: continue
                if (d.optInt("day", -2) == todayDay) {
                    status = d.optString("status", status)
                    todayReward = d.optInt("reward", 0)
                    break
                }
            }
        }
        val streak = extra.optInt("consecutive_days", 0)
        if (status == "claimed") return if (streak > 1) "已签到（连续 $streak 天）" else "已签到（今日已领取）"
        if (status != "available") return "失败：今日签到暂不可领取"

        val claim = Net.send("https://lingxi.wps.cn/api/public/v1/tasks/daily_check_in/claim", "POST", h)
        if (claim.status == 401 || claim.status == 403) return "wps_sid 已失效，请重新录入"
        val cFlag = claim.data.optString("result", "")
        if (claim.status !in 200..299 || (cFlag.isNotEmpty() && cFlag != "ok")) return "失败：${claim.msg}"
        val cData = claim.data.optJSONObject("data") ?: JSONObject()
        val reward = cData.optInt("reward_amount", 0).let { if (it > 0) it else todayReward }
        val newStreak = cData.optJSONObject("extra")?.optInt("consecutive_days", 0) ?: 0
        val pts = if (reward > 0) " +$reward 智点" else ""
        val sPart = if (newStreak > 1) "（连签 $newStreak 天）" else ""
        return "已领取$pts$sPart"
    }

    private fun xiaohuanxiong(a: SignAccount): String {
        val orgCode = a.extraString("orgCode")
        val digest = MessageDigest.getInstance("SHA-256")
            .digest("lingqian:${a.token}".toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
        val deviceId = "${digest.substring(0, 8)}-${digest.substring(8, 12)}-${digest.substring(12, 16)}-${digest.substring(16, 20)}-${digest.substring(20, 32)}"
        val h = Net.xhxHeaders(a.token, deviceId, orgCode)
        val settingPath = if (orgCode.isNotEmpty()) "/api/web/org/user/office/v1/setting_info" else "/api/web/office/v3/setting_info"
        val settingRes = Net.send("https://xiaohuanxiong.com$settingPath", "GET", h)
        if (settingRes.status == 401 || settingRes.status == 403) return "登录已失效，请重新录入 xhx_token"
        val settingPoints = settingRes.data.optJSONObject("data")
            ?.optJSONObject("daily_point_claim")?.optInt("points", 0) ?: 0

        val grantRes = Net.send("https://xiaohuanxiong.com/api/web/desktop/v1/login/points/grant", "POST", h)
        if (grantRes.status == 401 || grantRes.status == 403) return "登录已失效，请重新录入 xhx_token"
        if (grantRes.status !in 200..299 || (grantRes.data.has("code") && grantRes.data.optInt("code", 0) != 0)) {
            return "失败：${grantRes.msg}"
        }
        val gData = grantRes.data.optJSONObject("data") ?: JSONObject()
        val popupPts = gData.optJSONObject("popup")?.optInt("points", 0) ?: 0
        val points = when {
            popupPts > 0 -> popupPts
            gData.optInt("points", 0) > 0 -> gData.optInt("points", 0)
            else -> settingPoints
        }
        return if (gData.optBoolean("granted", false)) {
            if (points > 0) "已领取 +$points 积分" else "已领取（金额待核实）"
        } else {
            if (points > 0) "已签到（今日已领 +$points 积分）" else "已签到（今日已领取）"
        }
    }

    private fun refreshLobsterai(a: SignAccount) {
        if (a.refreshToken.isBlank()) throw Exception("Token 已过期且无 refreshToken")
        val r = Net.send(
            "https://lobsterai-server.youdao.com/api/auth/refresh",
            "POST",
            Net.lobsteraiHeaders(),
            JSONObject().put("refreshToken", a.refreshToken).toString(),
        )
        val data = r.data.optJSONObject("data")
        if (r.status != 200 || r.code != 0 || data == null || data.optString("accessToken").isBlank()) {
            throw Exception("LobsterAI 续期失败，请重新录入 Token")
        }
        a.token = data.optString("accessToken")
        a.refreshToken = data.optString("refreshToken", a.refreshToken)
        a.expiresAt = Net.jwtExpMs(a.token)
    }

    private fun lobsterai(a: SignAccount): String {
        val slot = Net.send(
            "https://lobsterai-server.youdao.com/api/client-activities/slot?placement=desktop_sidebar&clientVersion=2026.12.17&containerApiVersion=2&platform=darwin",
            "GET",
            Net.lobsteraiHeaders(),
        )
        if (slot.status != 200 || slot.code != 0) return "失败：读取活动位 ${slot.msg}"
        val activity = slot.data.optJSONObject("data")?.optJSONObject("activity")
            ?: return "当前暂无开放的签到活动"
        val actCode = activity.optString("activityCode", "")
        val rev = activity.optInt("configRevision", 0)
        if (actCode.isBlank()) return "当前暂无开放的签到活动"

        val encoded = URLEncoder.encode(actCode, "UTF-8")
        var ctx = Net.send(
            "https://lobsterai-server.youdao.com/api/client-activities/$encoded/context?configRevision=$rev",
            "GET",
            Net.lobsteraiHeaders(a.token),
        )
        if (ctx.status == 401 || ctx.code == 40100) {
            refreshLobsterai(a)
            ctx = Net.send(
                "https://lobsterai-server.youdao.com/api/client-activities/$encoded/context?configRevision=$rev",
                "GET",
                Net.lobsteraiHeaders(a.token),
            )
        }
        if (ctx.status == 401 || ctx.code == 40100) return "授权已失效，请重新录入 Token"
        if (ctx.status != 200 || ctx.code != 0) return "失败：${ctx.msg}"
        val state = ctx.data.optJSONObject("data")?.optJSONObject("state") ?: JSONObject()
        val claimedDays = state.optInt("claimedDays", 0)
        val reward = state.optInt("rewardCredits", 0)
        if (state.optBoolean("claimedToday", false) || state.optBoolean("completed", false)) {
            return if (claimedDays > 0) "已签到（累计 $claimedDays 天）" else "已签到（今日已领取）"
        }

        val body = JSONObject()
            .put("configRevision", rev)
            .put("idempotencyKey", hexId(24))
            .put("payload", JSONObject())
            .toString()
        val claim = Net.send(
            "https://lobsterai-server.youdao.com/api/client-activities/$encoded/actions/check_in",
            "POST",
            Net.lobsteraiHeaders(a.token),
            body,
        )
        val cData = claim.data.optJSONObject("data") ?: JSONObject()
        if (claim.code == 51104 || cData.optBoolean("replayed", false)) return "已签到（今日已领取）"
        if (claim.status == 401 || claim.code == 40100 || claim.code == 51102) return "授权已失效，请重新录入 Token"
        if (claim.code == 51100 || claim.code == 51101) return "当前活动暂未开放"
        if (claim.status !in 200..299 || claim.code != 0) return "失败：${claim.msg}"
        val resObj = cData.optJSONObject("result") ?: JSONObject()
        val credits = resObj.optInt("creditsGranted", 0).let { if (it > 0) it else reward }
        val days = resObj.optInt("claimedDays", 0).let { if (it > 0) it else claimedDays + 1 }
        val pts = if (credits > 0) " +$credits 积分" else ""
        val dPart = if (days > 0) "（累计 $days 天）" else ""
        return "已领取$pts$dPart"
    }

    private fun newApi(a: SignAccount): String {
        val host = Net.normalizeCustomHttpsHost(a.host)
            ?: return "失败：站点域名无效（需合法 HTTPS 域名）"
        val r = Net.send(
            "https://$host/api/user/checkin",
            "POST",
            Net.newApiHeaders(a.token, a.extraString("apiUser")),
            allowedCustomHost = host,
        )
        if (r.status == 401 || r.status == 403) return "授权已失效，请更新 Cookie/Token"
        if (r.status == 404) return "失败：站点不支持 /api/user/checkin"
        val success = r.data.optBoolean("success", false)
        val msg = r.msg
        if (r.status in 200..299) {
            if (success) {
                val awardedRaw = r.data.optJSONObject("data")?.optDouble("quota_awarded", 0.0) ?: 0.0
                if (awardedRaw > 0.0) {
                    val formatted = String.format(Locale.US, "%.2f", awardedRaw / 500000.0)
                    return "已领取 +$$formatted"
                }
                return if (msg.isNotEmpty() && msg != "HTTP 200") "已领取（$msg）" else "已领取"
            }
            if (msg.contains("已签到") || msg.contains("already") || msg.contains("重复")) {
                return "已签到（今日已领取）"
            }
            return "失败：$msg"
        }
        return "失败：HTTP ${r.status} $msg"
    }

    private fun hexId(length: Int): String {
        val bytes = ByteArray((length + 1) / 2)
        random.nextBytes(bytes)
        return bytes.joinToString("") { "%02x".format(it) }.take(length)
    }
}
