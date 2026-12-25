package iq.academy.academy_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

// دراستي اليوم on the phone's home screen: today's minutes against the goal,
// the streak and the exam countdown, written by the app (lib/data/study_goal.dart).
class StudyWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.study_widget)
            v.setTextViewText(R.id.w_today, widgetData.getString("w_today", null) ?: "افتح التطبيق وابدي دراستك")
            v.setProgressBar(R.id.w_bar, 100, widgetData.getInt("w_pct", 0), false)
            val streak = widgetData.getString("w_streak", "") ?: ""
            v.setTextViewText(R.id.w_streak, streak)
            v.setViewVisibility(R.id.w_streak, if (streak.isEmpty()) View.GONE else View.VISIBLE)
            val cd = widgetData.getString("w_count", "") ?: ""
            v.setTextViewText(R.id.w_count, cd)
            v.setViewVisibility(R.id.w_count, if (cd.isEmpty()) View.GONE else View.VISIBLE)
            v.setOnClickPendingIntent(R.id.w_root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java))
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
