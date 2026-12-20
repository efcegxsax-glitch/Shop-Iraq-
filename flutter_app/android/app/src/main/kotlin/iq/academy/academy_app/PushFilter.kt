package iq.academy.academy_app

import android.content.Context
import com.onesignal.notifications.INotificationReceivedEvent
import com.onesignal.notifications.INotificationServiceExtension
import org.json.JSONObject

/**
 * OneSignal hands every push here before it shows. A push of a kind the
 * student switched off in the app's notification settings is dropped, even
 * while the app is closed (the same rules as the website's Android app,
 * PushFilter.java). The switches are written by the Dart side (lib/data/push.dart)
 * into the app's shared preferences: isp_pn_off and isp_pn_tgoff, as ",a,b,".
 */
class PushFilter : INotificationServiceExtension {
    override fun onNotificationReceived(event: INotificationReceivedEvent) {
        try {
            if (blocked(event.context, event.notification.additionalData)) event.preventDefault()
        } catch (_: Throwable) {
        }
    }

    companion object {
        fun blocked(ctx: Context, d: JSONObject?): Boolean {
            if (d == null) return false
            val p = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val off = p.getString("flutter.isp_pn_off", ",") ?: ","
            val tgOff = p.getString("flutter.isp_pn_tgoff", ",") ?: ","
            fun on(k: String) = !off.contains(",$k,")
            val kind = d.optString("kind", "")
            if (kind == "msg" || kind == "call" || kind == "shan") return !on(kind)
            val cat = d.optString("cat", "").lowercase()
            if (cat.isNotEmpty() && !on(cat)) return true
            if (d.has("nb") && !on("tgnews")) return true
            if (d.has("motiv") && !on("motiv")) return true
            if (d.has("coach") && !on("coach")) return true
            if (d.has("tube") && !on("tube")) return true
            if (d.has("tb") && !on("lec")) return true
            if (d.has("tg")) {
                if (!on("tg")) return true
                val ch = d.optString("tg", "").lowercase()
                if (ch.isNotEmpty() && tgOff.contains(",$ch,")) return true
            }
            return false
        }
    }
}
