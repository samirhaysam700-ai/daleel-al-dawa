package com.samirhaysam.daleelaldawa

import android.animation.ObjectAnimator
import android.animation.PropertyValuesHolder
import android.animation.ValueAnimator
import android.app.Activity
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.animation.AccelerateDecelerateInterpolator
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import java.util.Calendar
import java.util.Locale

class AlarmActivity : Activity() {

    private var doseKey: String = ""
    private var medName: String = ""
    private var medDose: String = ""
    private var scheduledTime: String = ""
    private var phase: Int = 0
    private var userActed = false

    private lateinit var badgeView: TextView
    private lateinit var clockView: TextView
    private lateinit var medNameView: TextView
    private lateinit var medDoseView: TextView
    private lateinit var scheduledInfoView: TextView
    private lateinit var actionsContainer: LinearLayout
    private lateinit var hintView: TextView
    private lateinit var pulseRingOuter: View
    private lateinit var pulseRingInner: View

    private val clockHandler = Handler(Looper.getMainLooper())
    private var outerAnim: ObjectAnimator? = null
    private var innerAnim: ObjectAnimator? = null

    private val stateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val changedKey = intent.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY)
            val reason = intent.getStringExtra(JoraaConstants.EXTRA_CLOSE_REASON)
            if (changedKey == doseKey && reason in setOf("taken", "missed", "close_alarm")) {
                userActed = true
                finish()
            }
        }
    }

    private val clockRunnable = object : Runnable {
        override fun run() {
            updateClock()
            clockHandler.postDelayed(this, 10_000L)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureLockscreenWindow()
        readExtras(intent)
        setContentView(buildUi())
        bindData()
        startPulseAnimations()
        registerStateReceiver()
        clockHandler.post(clockRunnable)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        userActed = false
        readExtras(intent)
        bindData()
    }

    private fun configureLockscreenWindow() {
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            km.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
            )
        }
        window.decorView.layoutDirection = View.LAYOUT_DIRECTION_RTL
    }

    private fun readExtras(intent: Intent?) {
        doseKey = intent?.getStringExtra(JoraaConstants.EXTRA_DOSE_KEY)
            ?: AlarmForegroundService.currentDoseKey.orEmpty()
        medName = intent?.getStringExtra(JoraaConstants.EXTRA_MED_NAME) ?: "موعد العلاج"
        medDose = intent?.getStringExtra(JoraaConstants.EXTRA_MED_DOSE).orEmpty()
        scheduledTime = intent?.getStringExtra(JoraaConstants.EXTRA_SCHEDULED_TIME).orEmpty()
        phase = intent?.getIntExtra(JoraaConstants.EXTRA_PHASE, AlarmForegroundService.currentPhase) ?: 0
    }

    private fun tf(bold: Boolean = false): Typeface {
        return try {
            val id = if (bold) R.font.sf_arabic_semibold else R.font.sf_arabic_regular
            resources.getFont(id)
        } catch (_: Exception) {
            if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        }
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    private fun buildUi(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding(dp(24), dp(48), dp(24), dp(36))
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(
                    Color.parseColor("#071426"),
                    Color.parseColor("#0D2B52"),
                    Color.parseColor("#154684")
                )
            )
        }

        badgeView = TextView(this).apply {
            textSize = 15f
            typeface = tf(true)
            setTextColor(Color.parseColor("#BAE6FD"))
            gravity = Gravity.CENTER
            setPadding(dp(20), dp(10), dp(20), dp(10))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(50).toFloat()
                setColor(Color.parseColor("#26FFFFFF"))
                setStroke(dp(1), Color.parseColor("#44BAE6FD"))
            }
        }
        root.addView(badgeView)

        clockView = TextView(this).apply {
            textSize = 48f
            typeface = tf(true)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, dp(20), 0, dp(6))
        }
        root.addView(clockView)

        val emblemFrame = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(170), dp(170)).apply {
                topMargin = dp(10)
                bottomMargin = dp(18)
                gravity = Gravity.CENTER_HORIZONTAL
            }
        }

        pulseRingOuter = View(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(156), dp(156), Gravity.CENTER)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1838BDF8"))
            }
        }
        pulseRingInner = View(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(122), dp(122), Gravity.CENTER)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#2C2196F3"))
            }
        }
        val iconCircle = TextView(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(92), dp(92), Gravity.CENTER)
            text = "💊"
            textSize = 40f
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1976D2"))
                setStroke(dp(2), Color.parseColor("#99FFFFFF"))
            }
        }
        emblemFrame.addView(pulseRingOuter)
        emblemFrame.addView(pulseRingInner)
        emblemFrame.addView(iconCircle)
        root.addView(emblemFrame)

        medNameView = TextView(this).apply {
            textSize = 30f
            typeface = tf(true)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(dp(8), dp(4), dp(8), dp(8))
        }
        root.addView(medNameView)

        medDoseView = TextView(this).apply {
            textSize = 18f
            setTextColor(Color.parseColor("#D1FAE5"))
            gravity = Gravity.CENTER
            setPadding(dp(22), dp(10), dp(22), dp(10))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(18).toFloat()
                setColor(Color.parseColor("#22FFFFFF"))
            }
        }
        root.addView(
            medDoseView,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(10) }
        )

        scheduledInfoView = TextView(this).apply {
            textSize = 14f
            setTextColor(Color.parseColor("#99E6D4"))
            gravity = Gravity.CENTER
        }
        root.addView(scheduledInfoView)

        val spacer = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, 0, 1f)
        }
        root.addView(spacer)

        actionsContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        }
        root.addView(actionsContainer)

        hintView = TextView(this).apply {
            textSize = 13f
            setTextColor(Color.parseColor("#B8DFD6"))
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(14), dp(12), 0)
        }
        root.addView(hintView)

        return root
    }

    private fun bindData() {
        updateClock()
        medNameView.text = medName
        medDoseView.text = if (medDose.isNotBlank()) medDose else "الجرعة المحددة"
        medDoseView.visibility = View.VISIBLE

        if (scheduledTime.isNotBlank()) {
            scheduledInfoView.text = "الميعاد الأصلي: ${AlarmScheduler.formatArabicTime(scheduledTime)}"
            scheduledInfoView.visibility = View.VISIBLE
        } else {
            scheduledInfoView.visibility = View.GONE
        }

        actionsContainer.removeAllViews()
        if (phase == 0) {
            badgeView.text = "🔔 حان موعد جرعتك الآن"
            badgeView.setTextColor(Color.parseColor("#BAE6FD"))

            val stopBtn = makeActionButton(
                label = "إيقاف الصوت",
                bgColor = Color.parseColor("#FFFFFF"),
                textColor = Color.parseColor("#0D47A1"),
                heightDp = 66,
                textSizeSp = 21f
            ) {
                dispatchAction(JoraaConstants.ACTION_STOP_SOUND)
            }
            actionsContainer.addView(stopBtn)
            hintView.text = "بعد إيقاف الصوت بـ 5 دقائق سيرن المنبه مرة أخرى لتأكيد أخذ الجرعة"
        } else {
            badgeView.text = "⏰ تذكير بالجرعة — هل أخذتها؟"
            badgeView.setTextColor(Color.parseColor("#FDE68A"))

            val takenBtn = makeActionButton(
                label = "أخدته ✓",
                bgColor = Color.parseColor("#10B981"),
                textColor = Color.WHITE,
                heightDp = 66,
                textSizeSp = 21f
            ) {
                dispatchAction(JoraaConstants.ACTION_TAKEN)
            }
            val notYetBtn = makeActionButton(
                label = "لسه مأخدتوش",
                bgColor = Color.parseColor("#F59E0B"),
                textColor = Color.parseColor("#1C1917"),
                heightDp = 60,
                textSizeSp = 18.5f
            ) {
                dispatchAction(JoraaConstants.ACTION_NOT_YET)
            }
            actionsContainer.addView(takenBtn)
            actionsContainer.addView(
                notYetBtn,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    dp(60)
                ).apply { topMargin = dp(14) }
            )
            hintView.text = "لو اخترت \"لسه مأخدتوش\" أو أغلقت الشاشة سيرن المنبه مجدداً بعد 5 دقائق"
        }
    }

    private fun makeActionButton(
        label: String,
        bgColor: Int,
        textColor: Int,
        heightDp: Int,
        textSizeSp: Float,
        onClick: () -> Unit,
    ): Button {
        return Button(this).apply {
            text = label
            textSize = textSizeSp
            typeface = tf(true)
            setTextColor(textColor)
            isAllCaps = false
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(22).toFloat()
                setColor(bgColor)
            }
            elevation = dp(4).toFloat()
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(heightDp)
            )
            setOnClickListener {
                if (!userActed) {
                    userActed = true
                    onClick()
                }
            }
        }
    }

    private fun dispatchAction(action: String) {
        val intent = Intent(this, AlarmReceiver::class.java).apply {
            this.action = action
            putExtra(JoraaConstants.EXTRA_DOSE_KEY, doseKey)
        }
        sendBroadcast(intent)
        finish()
    }

    private fun updateClock() {
        val cal = Calendar.getInstance()
        val hhmm = String.format(
            Locale.US,
            "%02d:%02d",
            cal.get(Calendar.HOUR_OF_DAY),
            cal.get(Calendar.MINUTE)
        )
        clockView.text = AlarmScheduler.formatArabicTime(hhmm)
    }

    private fun startPulseAnimations() {
        outerAnim = ObjectAnimator.ofPropertyValuesHolder(
            pulseRingOuter,
            PropertyValuesHolder.ofFloat(View.SCALE_X, 0.92f, 1.18f),
            PropertyValuesHolder.ofFloat(View.SCALE_Y, 0.92f, 1.18f),
            PropertyValuesHolder.ofFloat(View.ALPHA, 0.9f, 0.25f)
        ).apply {
            duration = 1400L
            repeatCount = ValueAnimator.INFINITE
            repeatMode = ValueAnimator.REVERSE
            interpolator = AccelerateDecelerateInterpolator()
            start()
        }

        innerAnim = ObjectAnimator.ofPropertyValuesHolder(
            pulseRingInner,
            PropertyValuesHolder.ofFloat(View.SCALE_X, 0.95f, 1.10f),
            PropertyValuesHolder.ofFloat(View.SCALE_Y, 0.95f, 1.10f),
            PropertyValuesHolder.ofFloat(View.ALPHA, 0.95f, 0.45f)
        ).apply {
            duration = 950L
            repeatCount = ValueAnimator.INFINITE
            repeatMode = ValueAnimator.REVERSE
            interpolator = AccelerateDecelerateInterpolator()
            start()
        }
    }

    private fun registerStateReceiver() {
        val filter = IntentFilter(JoraaConstants.ACTION_ALARM_STATE_CHANGED)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(stateReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(stateReceiver, filter)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (!userActed && doseKey.isNotBlank()) {
            userActed = true
            dispatchAction(JoraaConstants.ACTION_DISMISS)
        } else {
            super.onBackPressed()
        }
    }

    override fun onDestroy() {
        clockHandler.removeCallbacks(clockRunnable)
        outerAnim?.cancel()
        innerAnim?.cancel()
        try {
            unregisterReceiver(stateReceiver)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }
}
