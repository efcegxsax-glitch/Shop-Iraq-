package iq.studentplatform.app;

import android.content.Context;
import org.json.JSONObject;

/**
 * The student's notification switches, kept on the phone (written by the page through IspNative.setOff), so a push of a kind
 * that is switched off is dropped right here, before it is shown. The server also skips them through OneSignal tags, but
 * OneSignal keeps only a few tags per user on the free plan and refuses more, so the switches did not reach it: this is the
 * check that always works.
 */
public final class PushFilter {
    private PushFilter() {}

    public static void save(Context ctx, String off, String tgOff) {
        try {
            ctx.getSharedPreferences("isp", Context.MODE_PRIVATE).edit()
                .putString("pnOff", "," + clean(off) + ",").putString("pnTgOff", "," + clean(tgOff) + ",").apply();
        } catch (Throwable ignored) {}
    }

    private static String clean(String s) { return s == null ? "" : s.toLowerCase().replaceAll("[^a-z0-9_,]", ""); }

    /** true when this push belongs to a kind the student switched off */
    public static boolean blocked(Context ctx, JSONObject d) {
        if (d == null) return false;
        String off, tgOff;
        try {
            off = ctx.getSharedPreferences("isp", Context.MODE_PRIVATE).getString("pnOff", ",");
            tgOff = ctx.getSharedPreferences("isp", Context.MODE_PRIVATE).getString("pnTgOff", ",");
        } catch (Throwable t) { return false; }
        if (off == null) off = ",";
        String k = d.optString("kind", "");
        if (k.equals("msg") || k.equals("call")) return off.contains("," + k + ",");
        String cat = d.optString("cat", "");
        if (!cat.isEmpty() && off.contains("," + cat.toLowerCase() + ",")) return true;
        if (d.has("nb") && off.contains(",tgnews,")) return true;
        if (d.has("motiv") && off.contains(",motiv,")) return true;
        if (d.has("coach") && off.contains(",coach,")) return true;
        if (d.has("tube") && off.contains(",tube,")) return true;
        if (d.has("tb") && off.contains(",lec,")) return true;
        if (d.has("tg")) {
            if (off.contains(",tg,")) return true;
            String ch = d.optString("tg", "").toLowerCase();
            if (!ch.isEmpty() && tgOff != null && tgOff.contains("," + ch + ",")) return true;
        }
        return false;
    }
}
