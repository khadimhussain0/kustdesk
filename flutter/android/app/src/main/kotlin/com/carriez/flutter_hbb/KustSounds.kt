package com.carriez.flutter_hbb

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool

// Kustdesk: mouse click and wheel sounds for the trackpad panel.
// SoundPool keeps the samples decoded in memory, so playback is near-instant.
object KustSounds {
    private var pool: SoundPool? = null
    private val ids = HashMap<String, Int>()
    private val loaded = HashSet<Int>()

    fun play(context: Context, name: String) {
        val p = pool ?: create(context.applicationContext)
        val id = ids[name] ?: return
        if (id in loaded) {
            p.play(id, 1f, 1f, 1, 0, 1f)
        }
    }

    private fun create(context: Context): SoundPool {
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val p = SoundPool.Builder().setMaxStreams(6).setAudioAttributes(attrs).build()
        p.setOnLoadCompleteListener { _, sampleId, status ->
            if (status == 0) loaded.add(sampleId)
        }
        ids["down"] = p.load(context, R.raw.kust_click_down, 1)
        ids["up"] = p.load(context, R.raw.kust_click_up, 1)
        ids["tick"] = p.load(context, R.raw.kust_wheel_tick, 1)
        pool = p
        return p
    }
}
