package com.example.crate

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.KeyEvent
import android.widget.RemoteViews

class NowPlayingWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, view(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val command = when (intent.action) {
            PLAY_PAUSE -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
            NEXT -> KeyEvent.KEYCODE_MEDIA_NEXT
            else -> return
        }
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.getBoolean("active", false)) {
            val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(open)
            return
        }
        val media = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
            component = ComponentName(context, "com.ryanheise.audioservice.MediaButtonReceiver")
            putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, command))
        }
        context.sendBroadcast(media)
    }

    companion object {
        private const val PREFS = "aura_widget"
        private const val PLAY_PAUSE = "com.example.crate.widget.PLAY_PAUSE"
        private const val NEXT = "com.example.crate.widget.NEXT"
        private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        fun update(context: Context, title: String?, artist: String?, playing: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("title", title).putString("artist", artist)
                .putBoolean("active", title != null).putBoolean("playing", playing).apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, NowPlayingWidget::class.java))
            for (id in ids) manager.updateAppWidget(id, view(context))
        }

        private fun view(context: Context): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            return RemoteViews(context.packageName, R.layout.now_playing_widget).apply {
                setTextViewText(R.id.widget_title, prefs.getString("title", null) ?: context.getString(R.string.app_name))
                setTextViewText(R.id.widget_artist, prefs.getString("artist", null) ?: "Open your library")
                setImageViewResource(R.id.widget_toggle,
                    if (prefs.getBoolean("playing", false)) android.R.drawable.ic_media_pause
                    else android.R.drawable.ic_media_play)
                val launch = Intent(context, MainActivity::class.java)
                setOnClickPendingIntent(R.id.widget_open, PendingIntent.getActivity(context, 201, launch, FLAGS))
                val toggle = Intent(context, NowPlayingWidget::class.java).setAction(PLAY_PAUSE)
                val next = Intent(context, NowPlayingWidget::class.java).setAction(NEXT)
                setOnClickPendingIntent(R.id.widget_toggle, PendingIntent.getBroadcast(context, 202, toggle, FLAGS))
                setOnClickPendingIntent(R.id.widget_next, PendingIntent.getBroadcast(context, 203, next, FLAGS))
            }
        }
    }
}
