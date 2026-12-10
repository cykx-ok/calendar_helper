package com.local.todobirthday

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.BitmapDrawable
import android.app.WallpaperManager
import android.text.TextPaint
import android.text.TextUtils
import java.time.LocalDate
import java.io.File

/**
 * 桌面卡片的所有画法都在这里：壁纸引擎调 [draw]，设置页的预览也调同一份，
 * 看到的就是桌面上的样子。
 */
class CardPainter(private val context: Context) {

    private val density = context.resources.displayMetrics.density
    private val scaled = context.resources.displayMetrics.scaledDensity

    private fun dp(value: Float) = value * density

    fun cardWidth(wide: Boolean) = if (wide) dp(322f) else dp(160f)

    /** 宽卡有几条待办就多高，空着的时候不摆一张大空卡。 */
    fun cardHeight(wide: Boolean, rows: Int = 3) =
        if (wide) dp(64f) + dp(28f) * rows.coerceIn(1, 3) else dp(126f)

    /** 壁纸底：用户现在的壁纸铺满；读不到就退成深色渐变。 */
    fun background(width: Int, height: Int): Bitmap? {
        val target = runCatching { Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888) }.getOrNull() ?: return null
        val canvas = Canvas(target)
        var painted = false
        runCatching {
            val manager = WallpaperManager.getInstance(context)
            val drawable = manager.drawable
            val bitmap = when (drawable) {
                is BitmapDrawable -> drawable.bitmap
                null -> null
                else -> Bitmap.createBitmap(
                    drawable.intrinsicWidth.coerceAtLeast(1),
                    drawable.intrinsicHeight.coerceAtLeast(1),
                    Bitmap.Config.ARGB_8888
                ).also { drawable.setBounds(0, 0, it.width, it.height); drawable.draw(Canvas(it)) }
            }
            if (bitmap != null && bitmap.width > 0 && bitmap.height > 0) {
                val scale = maxOf(width.toFloat() / bitmap.width, height.toFloat() / bitmap.height)
                val dw = bitmap.width * scale
                val dh = bitmap.height * scale
                val left = (width - dw) / 2f
                val top = (height - dh) / 2f
                canvas.drawBitmap(
                    bitmap, null,
                    RectF(left, top, left + dw, top + dh),
                    Paint(Paint.FILTER_BITMAP_FLAG)
                )
                painted = true
            }
        }
        if (!painted) {
            val shader = LinearGradient(
                0f, 0f, 0f, height.toFloat(),
                intArrayOf(Color.parseColor("#15161A"), Color.parseColor("#232026"), Color.parseColor("#121316")),
                floatArrayOf(0f, 0.62f, 1f),
                Shader.TileMode.CLAMP
            )
            canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), Paint().apply { this.shader = shader })
        }
        return target
    }

    /** 返回卡片在画布上的位置，供点击判定用。 */
    fun draw(
        canvas: Canvas,
        width: Int,
        height: Int,
        wide: Boolean,
        x: Float,
        y: Float,
    ): RectF {
        val snapshot = runCatching { CalendarWidget.snapshot(context) }.getOrNull()
        val rows = snapshot?.todos?.take(3)?.size?.coerceAtLeast(1) ?: 1
        val cardW = cardWidth(wide)
        val cardH = cardHeight(wide, rows)
        val left = x.coerceIn(0f, (width - cardW).coerceAtLeast(0f))
        val top = y.coerceIn(0f, (height - cardH).coerceAtLeast(0f))
        val rect = RectF(left, top, left + cardW, top + cardH)
        val radius = dp(20f)

        // 卡片下的影子，让它在壁纸上有一点厚度
        canvas.drawRoundRect(
            RectF(rect.left, rect.top + dp(5f), rect.right, rect.bottom + dp(5f)),
            radius, radius,
            Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#33000000") }
        )
        canvas.drawRoundRect(
            rect, radius, radius,
            Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#F51A1B20") }
        )
        canvas.drawRoundRect(
            rect, radius, radius,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = dp(0.8f)
                color = Color.parseColor("#2EFFFFFF")
            }
        )

        val head = textPaint(11f, "#99FFFFFF")
        val day = textPaint(44f, "#FFFFFF").apply { typeface = Typeface.create(Typeface.SERIF, Typeface.BOLD) }
        val month = textPaint(10f, "#8CFFFFFF")
        val summary = textPaint(11.5f, "#E8A87C").apply { typeface = Typeface.create(Typeface.SERIF, Typeface.NORMAL) }
        val next = textPaint(10f, "#73FFFFFF")

        val today = LocalDate.now()
        val week = arrayOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")[today.dayOfWeek.value - 1]
        val lunar = runCatching { Lunar.label(today) }.getOrDefault("")
        val headText = if (lunar.isBlank()) week else "$week · $lunar"

        val pad = dp(15f)
        val contentLeft = rect.left + pad
        val contentTop = rect.top + pad

        canvas.drawText(headText, contentLeft, contentTop + dp(9f), head)

        val dayY = contentTop + dp(48f)
        val dayText = today.dayOfMonth.toString()
        canvas.drawText(dayText, contentLeft, dayY, day)
        canvas.drawText(
            "${today.monthValue} 月",
            contentLeft + day.measureText(dayText) + dp(5f),
            dayY - dp(1f),
            month
        )

        val lineY = contentTop + dp(58f)
        // 宽卡的横线只画到竖分隔线为止，别横穿右边那一列待办
        val lineRight = if (wide) rect.left + pad + dp(80f) else rect.right - pad
        canvas.drawLine(
            contentLeft, lineY, lineRight, lineY,
            Paint().apply { color = Color.parseColor("#24FFFFFF"); strokeWidth = dp(0.8f) }
        )

        val summaryText: String
        val nextText: String
        if (snapshot == null) {
            summaryText = "点一下，记一件事"
            nextText = ""
        } else {
            summaryText = when {
                snapshot.openCount == 0 -> "今天没有要办的事"
                snapshot.lateCount > 0 -> "${snapshot.openCount} 项待办 · ${snapshot.lateCount} 项逾期"
                else -> "${snapshot.openCount} 项待办"
            }
            nextText = when {
                snapshot.todos.isNotEmpty() -> snapshot.todos.first().first
                snapshot.eventsShort.isNotEmpty() -> snapshot.eventsShort.first()
                snapshot.birthdays.isNotEmpty() -> snapshot.birthdays.first()
                else -> "点一下，记一件事"
            }
        }

        if (!wide) {
            canvas.drawText(clip(summaryText, summary, rect.width() - pad * 2), contentLeft, contentTop + dp(76f), summary)
            if (nextText.isNotEmpty()) {
                canvas.drawText(clip(nextText, next, rect.width() - pad * 2), contentLeft, contentTop + dp(93f), next)
            }
        } else {
            drawWide(canvas, rect, pad, summary, next, summaryText, snapshot)
        }
        return rect
    }

    private fun drawWide(
        canvas: Canvas,
        rect: RectF,
        pad: Float,
        summary: Paint,
        next: Paint,
        summaryText: String,
        snapshot: CalendarWidget.Snapshot?,
    ) {
        val dividerX = rect.left + pad + dp(98f)
        canvas.drawLine(
            dividerX, rect.top + dp(18f), dividerX, rect.bottom - dp(18f),
            Paint().apply { color = Color.parseColor("#24FFFFFF"); strokeWidth = dp(0.8f) }
        )

        val left = dividerX + dp(14f)
        val maxWidth = rect.right - pad - left
        canvas.drawText(clip(summaryText, summary, maxWidth), left, rect.top + dp(24f), summary)

        val items = snapshot?.todos?.take(3).orEmpty()
        if (items.isEmpty()) {
            canvas.drawText("今天空着，点一下加一件", left, rect.top + dp(52f), next)
            return
        }

        val title = textPaint(11.5f, "#F2FFFFFF")
        val label = textPaint(9.5f, "#70FFFFFF")
        val lateLabel = textPaint(9.5f, "#E8A87C")
        val dot = Paint(Paint.ANTI_ALIAS_FLAG)

        var baseline = rect.top + dp(48f)
        items.forEach { pair ->
            val parts = pair.first.split(" · ")
            val name = parts.firstOrNull() ?: pair.first
            val whenText = parts.drop(1).joinToString(" · ")
            val isLate = snapshot?.lateIds?.contains(pair.second) == true

            dot.color = if (isLate) Color.parseColor("#E8A87C") else Color.parseColor("#8CFFFFFF")
            canvas.drawCircle(left + dp(2.5f), baseline - dp(3.5f), dp(2.4f), dot)

            canvas.drawText(clip(name, title, maxWidth - dp(12f)), left + dp(11f), baseline, title)
            if (whenText.isNotEmpty()) {
                val paint = if (isLate) lateLabel else label
                canvas.drawText(
                    clip(whenText, paint, maxWidth - dp(12f)),
                    left + dp(11f), baseline + dp(12f), paint
                )
            }
            baseline += dp(28f)
        }
    }

    private fun textPaint(sp: Float, color: String): Paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = sp * scaled
        this.color = Color.parseColor(color)
    }

    private fun clip(text: String, paint: Paint, maxWidth: Float): String {
        if (paint.measureText(text) <= maxWidth) return text
        return TextUtils.ellipsize(text, TextPaint(paint), maxWidth, TextUtils.TruncateAt.END).toString()
    }

    /** 设置页 / 交付截图用的预览：整屏壁纸 + 卡片。 */
    fun renderPreview(width: Int, height: Int, wide: Boolean): File? = runCatching {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        background(width, height)?.let { canvas.drawBitmap(it, 0f, 0f, null) }
        val prefs = context.getSharedPreferences(CardWallpaperService.PREFS, 0)
        val x = prefs.getInt(CardWallpaperService.KEY_X, (width - cardWidth(wide)).toInt() - dp(14f).toInt()).toFloat()
        val y = prefs.getInt(CardWallpaperService.KEY_Y, (height * 0.06f).toInt()).toFloat()
        draw(canvas, width, height, wide, x, y)
        val file = File(context.cacheDir, "wallpaper-preview.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        bitmap.recycle()
        file
    }.getOrNull()
}
