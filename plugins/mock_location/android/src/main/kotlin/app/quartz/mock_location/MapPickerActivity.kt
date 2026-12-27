package app.quartz.mock_location

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.Toast

/** Google Maps with a cross in the middle; its address always holds the middle's coordinates. */
class MapPickerActivity : Activity() {
    private lateinit var web: WebView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        web = createWebView()
        val map = FrameLayout(this).apply {
            addView(web, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            addView(Cross(this@MapPickerActivity), FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        }
        val use = Button(this).apply {
            text = intent.getStringExtra(LABEL)
            setOnClickListener { finishWithCentre() }
        }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            addView(map, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(use, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        }
        keepClearOfBars(root)
        setContentView(root)
        val start = intent.getStringExtra(START)
        web.loadUrl("https://www.google.com/maps" + if (start == null) "" else "/@$start,15z")
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun createWebView() = WebView(this).apply {
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.allowFileAccess = false
        settings.allowContentAccess = false
        // Google's phone page never updates its address and pushes its own app; this one does.
        settings.userAgentString = settings.userAgentString
            .replace(Regex("\\(Linux; Android[^)]*\\)"), "(X11; Linux x86_64)")
            .replace("Version/4.0 ", "")
            .replace(" Mobile", "")
        webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) =
                request.url.scheme != "https" || !isGoogle(request.url.host)
        }
    }

    private fun keepClearOfBars(root: View) = root.setOnApplyWindowInsetsListener { view, insets ->
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bars = insets.getInsets(
                WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout() or
                    WindowInsets.Type.ime(),
            )
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            WindowInsets.CONSUMED
        } else {
            view.onApplyWindowInsets(insets)
        }
    }

    private fun finishWithCentre() {
        val match = CENTRE.find(web.url.orEmpty())
        if (match == null) {
            Toast.makeText(this, intent.getStringExtra(NOT_READY), Toast.LENGTH_SHORT).show()
            return
        }
        val (latitude, longitude) = match.destructured
        setResult(
            RESULT_OK,
            Intent().putExtra(LATITUDE, latitude.toDouble()).putExtra(LONGITUDE, longitude.toDouble()),
        )
        finish()
    }

    override fun onDestroy() {
        web.destroy()
        super.onDestroy()
    }

    private class Cross(context: Context) : View(context) {
        private val unit = resources.displayMetrics.density
        private val outline = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            strokeWidth = 6 * unit
            strokeCap = Paint.Cap.ROUND
        }
        private val line = Paint(outline).apply {
            color = Color.RED
            strokeWidth = 2.5f * unit
        }

        override fun onDraw(canvas: Canvas) {
            val x = width / 2f
            val y = height / 2f
            for (paint in arrayOf(outline, line)) {
                canvas.drawLine(x - 14 * unit, y, x + 14 * unit, y, paint)
                canvas.drawLine(x, y - 14 * unit, x, y + 14 * unit, paint)
            }
        }
    }

    internal companion object {
        const val START = "start"
        const val LABEL = "label"
        const val NOT_READY = "not_ready"
        const val LATITUDE = "latitude"
        const val LONGITUDE = "longitude"

        private val CENTRE = Regex("/@(-?\\d+(?:\\.\\d+)?),(-?\\d+(?:\\.\\d+)?),")
        private val GOOGLE = Regex("(?:.+\\.)?google\\.(?:com|[a-z]{2}|com?\\.[a-z]{2})")

        fun isGoogle(host: String?) = host != null && GOOGLE.matches(host)
    }
}
