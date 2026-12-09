package com.hieudm.english_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Widget màn hình chính: từ của ngày, nghĩa, câu ví dụ, chuỗi ngày học và
 * trạng thái học hôm nay. App lưu sẵn từ của 14 ngày tới, nên widget tự đổi
 * từ mỗi ngày kể cả khi chưa mở app.
 */
class WordWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val today = SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())
        val raw = widgetData.getString("wotd_$today", null)
            ?: widgetData.getString("wotd_last", null)
        // word | meaning | example | emoji | ipa
        val parts = (raw ?: "").split('\u001F')
        val word = parts.getOrNull(0).orEmpty().ifEmpty { "hello" }
        val meaning = parts.getOrNull(1).orEmpty().ifEmpty { "xin chào" }
        val example = parts.getOrNull(2).orEmpty()
        val emoji = parts.getOrNull(3).orEmpty().ifEmpty { "📚" }
        val ipa = parts.getOrNull(4).orEmpty()

        val streak = widgetData.getString("streak", "0") ?: "0"
        val doneToday = widgetData.getString("done_day", "") == today
        val studyTime = widgetData.getString("study_time", "19:30") ?: "19:30"

        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.word_widget).apply {
                setTextViewText(R.id.widget_emoji, emoji)
                setTextViewText(R.id.widget_word, word)
                setTextViewText(R.id.widget_ipa, ipa)
                setViewVisibility(R.id.widget_ipa, if (ipa.isEmpty()) View.GONE else View.VISIBLE)
                setTextViewText(R.id.widget_meaning, meaning)
                setTextViewText(R.id.widget_example, example)
                setViewVisibility(R.id.widget_example, if (example.isEmpty()) View.GONE else View.VISIBLE)
                setTextViewText(R.id.widget_streak, "🔥 $streak ngày")
                setTextViewText(
                    R.id.widget_status,
                    if (doneToday) "✅ Hôm nay đã học" else "⏰ Chưa học · $studyTime",
                )
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(
                        context, MainActivity::class.java, Uri.parse("hoctienganh://open"),
                    ),
                )
                setOnClickPendingIntent(
                    R.id.widget_speak,
                    HomeWidgetLaunchIntent.getActivity(
                        context, MainActivity::class.java,
                        Uri.parse("hoctienganh://speak?word=" + Uri.encode(word)),
                    ),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
