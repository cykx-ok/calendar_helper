package com.local.todobirthday

import android.app.WallpaperManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.RectF
import android.os.Handler
import android.os.Looper
import android.service.wallpaper.WallpaperService
import android.view.MotionEvent
import android.view.SurfaceHolder
import java.time.LocalDate
import java.time.LocalTime

/**
 * 把卡片画在桌面壁纸上。
 *
 * 为什么是「壁纸」而不是小组件：这台 realme 的桌面把第三方 AppWidget 的入口掐了——
 * requestPinAppWidget 返回 true、系统也拉起了 AddItemActivity，但那个 Activity 15 毫秒内
 * 自己 finish()，卡片中心里也收不到第三方卡片。壁纸是桌面最底层，由 WallpaperService 自己画，
 * 不经过桌面白名单，所以卡片一定在桌面上：在图标下面、在应用后面，滑到哪页都在。
 */
class CardWallpaperService : WallpaperService() {

    companion object {
        const val PREFS = "wallpaper"
        const val KEY_X = "x"
        const val KEY_Y = "y"
        const val KEY_WIDE = "wide"

        @Volatile private var engine: CardEngine? = null

        fun component(context: Context) = ComponentName(context, CardWallpaperService::class.java)

        /** 当前桌面用的是不是我们这张壁纸。 */
        fun isActive(context: Context): Boolean = runCatching {
            val info = WallpaperManager.getInstance(context).wallpaperInfo ?: return false
            info.packageName == context.packageName &&
                info.serviceName == CardWallpaperService::class.java.name
        }.getOrDefault(false)

        /** 数据变了、或改了尺寸，让壁纸重画一帧。 */
        fun refresh() {
            engine?.invalidateNow()
        }
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        refresh()
    }

    override fun onCreateEngine(): Engine = CardEngine()

    inner class CardEngine : Engine() {

        private val handler = Handler(Looper.getMainLooper())
        private val painter = CardPainter(this@CardWallpaperService)
        private var visible = false
        private var width = 0
        private var height = 0
        private var background: Bitmap? = null
        private var cardRect = RectF()
        private var lastKey = ""

        private val tick = object : Runnable {
            override fun run() {
                if (!visible) return
                drawFrame(force = false)
                handler.postDelayed(this, 15_000)
            }
        }

        fun invalidateNow() {
            lastKey = ""
            if (visible) drawFrame(force = true)
        }

        override fun onCreate(surfaceHolder: SurfaceHolder) {
            super.onCreate(surfaceHolder)
            setTouchEventsEnabled(true)
            engine = this
        }

        override fun onDestroy() {
            if (engine === this) engine = null
            handler.removeCallbacksAndMessages(null)
            background?.recycle()
            background = null
            super.onDestroy()
        }

        override fun onVisibilityChanged(visible: Boolean) {
            this.visible = visible
            handler.removeCallbacks(tick)
            if (visible) {
                lastKey = ""
                drawFrame(force = true)
                handler.postDelayed(tick, 15_000)
            }
        }

        override fun onSurfaceChanged(holder: SurfaceHolder, format: Int, w: Int, h: Int) {
            super.onSurfaceChanged(holder, format, w, h)
            width = w
            height = h
            background?.recycle()
            background = painter.background(w, h)
            lastKey = ""
            drawFrame(force = true)
        }

        override fun onSurfaceDestroyed(holder: SurfaceHolder) {
            visible = false
            handler.removeCallbacks(tick)
            super.onSurfaceDestroyed(holder)
        }

        override fun onOffsetsChanged(
            xOffset: Float, yOffset: Float,
            xOffsetStep: Float, yOffsetStep: Float,
            xPixelOffset: Int, yPixelOffset: Int
        ) {
            // 壁纸只有一屏宽，不跟着桌面平移
        }

        override fun onTouchEvent(event: MotionEvent) {
            if (event.actionMasked == MotionEvent.ACTION_UP && cardRect.contains(event.x, event.y)) {
                runCatching {
                    startActivity(
                        Intent(this@CardWallpaperService, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                }
            }
            super.onTouchEvent(event)
        }

        private fun drawFrame(force: Boolean) {
            if (width <= 0 || height <= 0) return
            val key = "${LocalDate.now()}|${LocalTime.now().minute}|${Store.revision}"
            if (!force && key == lastKey) return
            val holder = surfaceHolder
            var canvas: Canvas? = null
            try {
                canvas = holder.lockCanvas()
                if (canvas != null) {
                    lastKey = key
                    canvas.drawColor(Color.BLACK)
                    background?.let { canvas.drawBitmap(it, 0f, 0f, null) }
                    val prefs = getSharedPreferences(PREFS, 0)
                    val wide = prefs.getBoolean(KEY_WIDE, false)
                    val x = prefs.getInt(KEY_X, (width - painter.cardWidth(wide)).toInt()).toFloat()
                    val y = prefs.getInt(KEY_Y, (height * 0.06f).toInt()).toFloat()
                    cardRect = painter.draw(canvas, width, height, wide, x, y)
                }
            } catch (_: Throwable) {
            } finally {
                if (canvas != null) runCatching { holder.unlockCanvasAndPost(canvas) }
            }
        }
    }
}
