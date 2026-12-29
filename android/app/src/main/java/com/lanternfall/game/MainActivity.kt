package com.lanternfall.game

import android.app.Activity
import android.content.Context
import android.content.pm.ActivityInfo
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.opengl.GLSurfaceView
import android.os.Build
import android.os.Bundle
import android.util.SparseArray
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.GridLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import android.widget.TextView
import java.io.File
import kotlin.math.hypot
import kotlin.math.min

class MainActivity : Activity() {
    private lateinit var glView: GLSurfaceView
    lateinit var renderer: GameRenderer
    private val prefs by lazy { getSharedPreferences("lf", Context.MODE_PRIVATE) }
    lateinit var overlay: HudOverlay
    private var settingsPanel: View? = null
    private var inventoryPanel: View? = null
    private var craftPanel: View? = null
    private var titlePanel: View? = null
    private var rootView: FrameLayout? = null
    val sound = SoundEngine()
    var gameState: GameState? = null

    val modal: Boolean get() = settingsPanel != null || inventoryPanel != null || craftPanel != null || titlePanel != null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= 28) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
        enterImmersive()

        renderer = GameRenderer()
        renderer.sensitivity = prefs.getFloat("sens", 1f)
        renderer.invertLook = prefs.getBoolean("invert", false)
        renderer.musicOn = prefs.getBoolean("music", true)
        renderer.soundOn = prefs.getBoolean("sound", true)
        sound.setSound(renderer.soundOn)
        sound.setMusic(renderer.musicOn)

        glView = GLSurfaceView(this)
        glView.setEGLContextClientVersion(3)
        glView.setRenderer(renderer)
        glView.renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY

        val root = FrameLayout(this)
        rootView = root
        root.addView(glView, FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        ))

        overlay = HudOverlay(this)
        overlay.setWillNotDraw(false)
        root.addView(overlay, FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        ))
        overlay.bringToFront()
        setContentView(root)
        openTitle()
        android.util.Log.i("Lanternfall", "MainActivity onCreate done")
    }

    private fun worldsDir(): File = File(filesDir, "worlds").also { it.mkdirs() }
    private fun listWorldFiles(): List<File> = worldsDir().listFiles()?.filter { it.extension == "lf" }?.sortedByDescending { it.lastModified() } ?: emptyList()

    fun startNewWorld(name: String, seed: Long, mode: GameMode) {
        val id = "w_${System.currentTimeMillis()}"
        val state = GameState.newWorld(name.ifBlank { "New World" }, seed, mode, id, File(worldsDir(), "$id.lf").absolutePath)
        state.avatar = loadAvatar()
        attachState(state)
        saveState()
        closeTitle()
    }

    fun loadWorld(file: File) {
        val text = runCatching { file.readText() }.getOrNull() ?: return
        val id = file.nameWithoutExtension
        val seed = text.lineSequence().firstOrNull { it.startsWith("seed=") }?.substringAfter("=")?.toLongOrNull() ?: 12345L
        val world = World(seed)
        val state = GameState.fromSave(world, text, id, file.absolutePath)
        attachState(state)
        closeTitle()
    }

    private fun attachState(state: GameState) {
        gameState = state
        renderer.setSession(state.world, state)
        state.onBreak = { runOnUiThread { sound.playBreak() } }
        state.onPlace = { runOnUiThread { sound.playPlace() } }
        overlay.selectedSlot = state.selectedSlot
    }

    fun saveState() {
        val s = gameState ?: return
        val path = s.filePath ?: File(worldsDir(), "${s.id}.lf").absolutePath
        s.filePath = path
        runCatching { File(path).writeText(s.serialize()) }
    }

    private fun loadAvatar(): AvatarStyle {
        val raw = prefs.getString("avatar", null) ?: return AvatarStyle()
        return AvatarStyle.decode(raw)
    }
    private fun saveAvatar(a: AvatarStyle) { prefs.edit().putString("avatar", a.encode()).apply() }

    private fun enterImmersive() {
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            )
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) enterImmersive()
    }

    fun togglePauseSettings() { if (settingsPanel != null) closeSettings() else openSettings() }

    fun openSettings() {
        if (settingsPanel != null) return
        renderer.paused = true
        val panel = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xEE1A1A1A.toInt()); setPadding(40, 24, 40, 24) }
        fun label(t: String) = TextView(this).apply { text = t; setTextColor(Color.WHITE); textSize = 16f }
        panel.addView(label("Paused"))
        panel.addView(label("Touch sensitivity"))
        val sens = SeekBar(this).apply {
            max = 25; progress = (renderer.sensitivity * 10).toInt().coerceIn(3, 25)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(sb: SeekBar?, p: Int, fromUser: Boolean) { renderer.sensitivity = (p.coerceAtLeast(3)) / 10f; prefs.edit().putFloat("sens", renderer.sensitivity).apply() }
                override fun onStartTrackingTouch(sb: SeekBar?) {}
                override fun onStopTrackingTouch(sb: SeekBar?) {}
            })
        }
        panel.addView(sens)
        val invert = Switch(this).apply { text = "Invert look"; setTextColor(Color.WHITE); isChecked = renderer.invertLook; setOnCheckedChangeListener { _, c -> renderer.invertLook = c; prefs.edit().putBoolean("invert", c).apply() } }
        panel.addView(invert)
        val third = Switch(this).apply { val s = gameState; text = "Third-person view"; setTextColor(Color.WHITE); isChecked = s?.thirdPerson == true; setOnCheckedChangeListener { _, c -> gameState?.thirdPerson = c } }
        panel.addView(third)
        fun btn(t: String, bg: Int, onClick: () -> Unit) = TextView(this).apply { text = t; setTextColor(Color.WHITE); textSize = 17f; setPadding(22, 12, 22, 12); setBackgroundColor(bg); setOnClickListener { onClick() } }
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        row.addView(btn("Resume", 0xFF4A7A4A.toInt()) { closeSettings() })
        row.addView(btn("Avatar", 0xFF6A5A8A.toInt()) { openAvatarEditor() })
        row.addView(btn("Save & Title", 0xFF8A5A4A.toInt()) { saveState(); closeSettings(); openTitle() })
        panel.addView(row)
        val lp = FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT)
        lp.gravity = Gravity.CENTER
        rootView?.addView(panel, lp); settingsPanel = panel
    }

    fun closeSettings() {
        val p = settingsPanel ?: return
        (p.parent as? FrameLayout)?.removeView(p); settingsPanel = null
        if (inventoryPanel == null && craftPanel == null && titlePanel == null) renderer.paused = false
    }

    fun openAvatarEditor() {
        val s = gameState ?: return
        val a = s.avatar
        val panel = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xEE1A1A1A.toInt()); setPadding(32, 20, 32, 20) }
        fun label(t: String) = TextView(this).apply { text = t; setTextColor(Color.WHITE); textSize = 15f }
        fun row(name: String, values: Array<String>, get: () -> Int, set: (Int) -> Unit) {
            val l = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
            val v = TextView(this).apply { setTextColor(Color.WHITE); textSize = 15f; text = "$name: ${values[get().coerceIn(0, values.lastIndex)]}" }
            fun btn(t: String, delta: Int) = TextView(this).apply { text = t; setTextColor(Color.WHITE); textSize = 18f; setPadding(18, 8, 18, 8); setBackgroundColor(0xFF555555.toInt()); setOnClickListener { val n = (get() + delta + values.size) % values.size; set(n); v.text = "$name: ${values[n]}"; saveAvatar(a) } }
            l.addView(btn("<", -1)); l.addView(v); l.addView(btn(">", 1)); panel.addView(l)
        }
        panel.addView(label("Avatar"))
        row("Skin", AvatarStyle.skinNames, { a.skinTone }, { a.skinTone = it })
        row("Hair", AvatarStyle.hairNames, { a.hairColor }, { a.hairColor = it })
        row("Hair style", AvatarStyle.hairStyleNames, { a.hairStyle }, { a.hairStyle = it })
        row("Shirt", AvatarStyle.shirtNames, { a.shirtColor }, { a.shirtColor = it })
        row("Trousers", AvatarStyle.trouserNames, { a.trouserColor }, { a.trouserColor = it })
        row("Face", AvatarStyle.faceNames, { a.face }, { a.face = it })
        val close = TextView(this).apply { text = "Done"; setTextColor(Color.WHITE); textSize = 18f; setPadding(24, 12, 24, 12); setBackgroundColor(0xFF4A7A4A.toInt()); setOnClickListener { (parent as? FrameLayout)?.removeView(panel); saveAvatar(a) } }
        panel.addView(close)
        val lp = FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT)
        lp.gravity = Gravity.CENTER
        rootView?.addView(panel, lp)
    }

    fun toggleInventory() { if (inventoryPanel != null) closeInventory() else openInventory() }
    fun openInventory() {
        if (inventoryPanel != null) return
        val s = gameState ?: return
        renderer.paused = true
        val panel = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xEE202020.toInt()); setPadding(24, 16, 24, 16) }
        panel.addView(TextView(this).apply { text = "Bag / Craft (tap recipe to craft)"; setTextColor(Color.WHITE); textSize = 16f })
        val grid = GridLayout(this).apply { columnCount = 9 }
        for (i in 0 until 36) {
            val st = s.inventory[i]
            val tv = TextView(this).apply {
                text = if (st == null) "-" else "${s.itemName(st.key)} x${st.count}"
                setTextColor(Color.WHITE); textSize = 11f; setPadding(8, 8, 8, 8); setBackgroundColor(0xFF3A3A3A.toInt())
            }
            val lp = GridLayout.LayoutParams(); lp.width = 170; lp.setMargins(2,2,2,2); grid.addView(tv, lp)
        }
        panel.addView(grid)
        val craftList = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        for (r in GameData.RECIPES) {
            val can = s.canCraft(r)
            val line = TextView(this).apply {
                text = (if (can) "[OK] " else "[..] ") + r.id + " (" + r.station + ")"
                setTextColor(if (can) 0xFFCCFFAA.toInt() else 0xFFAAAAAA.toInt()); textSize = 13f; setPadding(8,6,8,6)
                setOnClickListener { if (s.craft(r)) { closeInventory(); openInventory() } }
            }
            craftList.addView(line)
        }
        val scroll = ScrollView(this); scroll.addView(craftList); scroll.layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 360)
        panel.addView(scroll)
        panel.addView(TextView(this).apply { text = "Close"; setTextColor(Color.WHITE); textSize = 18f; setPadding(24, 10, 24, 10); setBackgroundColor(0xFF4A6A8A.toInt()); setOnClickListener { closeInventory() } })
        val lp = FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT); lp.gravity = Gravity.CENTER
        rootView?.addView(panel, lp); inventoryPanel = panel
    }
    fun closeInventory() { val p = inventoryPanel ?: return; (p.parent as? FrameLayout)?.removeView(p); inventoryPanel = null; if (settingsPanel == null && titlePanel == null) renderer.paused = false }

    fun openTitle() {
        if (titlePanel != null) return
        renderer.paused = true
        val panel = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xEE101820.toInt()); setPadding(40, 28, 40, 28) }
        panel.addView(TextView(this).apply { text = "Lanternfall"; setTextColor(Color.WHITE); textSize = 28f })
        panel.addView(TextView(this).apply { text = "Worlds"; setTextColor(0xFFCCDDCC.toInt()); textSize = 16f })
        for (f in listWorldFiles()) {
            val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            row.addView(TextView(this).apply { text = f.nameWithoutExtension; setTextColor(Color.WHITE); textSize = 16f; setPadding(12,10,12,10); setOnClickListener { loadWorld(f) } })
            panel.addView(row)
        }
        panel.addView(TextView(this).apply { text = "New World (Survival)"; setTextColor(Color.WHITE); textSize = 18f; setPadding(20,12,20,12); setBackgroundColor(0xFF4A7A4A.toInt()); setOnClickListener { startNewWorld("New World", System.currentTimeMillis() and 0x7FFFFFFF, GameMode.SURVIVAL) } })
        panel.addView(TextView(this).apply { text = "New World (Creative)"; setTextColor(Color.WHITE); textSize = 18f; setPadding(20,12,20,12); setBackgroundColor(0xFF5A6A9A.toInt()); setOnClickListener { startNewWorld("Creative World", System.currentTimeMillis() and 0x7FFFFFFF, GameMode.CREATIVE) } })
        val lp = FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT); lp.gravity = Gravity.CENTER
        rootView?.addView(panel, lp); titlePanel = panel
    }
    fun closeTitle() { val p = titlePanel ?: return; (p.parent as? FrameLayout)?.removeView(p); titlePanel = null; if (settingsPanel == null && inventoryPanel == null) renderer.paused = false }

    override fun onPause() { super.onPause(); saveState(); glView.onPause(); sound.setMusic(false) }
    override fun onResume() { super.onResume(); enterImmersive(); glView.onResume(); if (renderer.musicOn) sound.setMusic(true) }
    override fun onDestroy() { saveState(); super.onDestroy(); sound.release() }
}

/** HUD: hotbar bottom centre, Bag, round Jump/Break/Place/Pause at bottom right, joystick bottom left. */
class HudOverlay(val act: MainActivity) : View(act) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; textAlign = Paint.Align.CENTER }
    private val smallText = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
    private var s = 1f
    private var joyPointer = -1
    private var joyCx = 0f; private var joyCy = 0f
    private var joyX = 0f; private var joyY = 0f
    private var joyRadius = 105f
    private class Btn(val name: String, val cx: Float, val cy: Float, val r: Float, val rect: RectF?, val round: Boolean)
    private val buttons = ArrayList<Btn>()
    private val pressed = HashSet<String>()
    private val pointerButtons = SparseArray<String>()
    private var breakPointer = -1
    var selectedSlot = 0

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) { layoutButtons(w, h) }

    private fun layoutButtons(w: Int, h: Int) {
        buttons.clear()
        s = min(h / 1080f, w / 2222f)
        val wf = w.toFloat(); val hf = h.toFloat()
        val slot = 100f * s; val gap = 6f * s
        val total = slot * 9 + gap * 8
        val startX = (wf - total) / 2f
        val top = hf - slot - 14f * s
        for (i in 0 until 9) { val left = startX + i * (slot + gap); buttons.add(Btn("slot$i", 0f, 0f, 0f, RectF(left, top, left + slot, top + slot), false)) }
        val bagLeft = startX + total + 12f * s
        buttons.add(Btn("Bag", 0f, 0f, 0f, RectF(bagLeft, top, bagLeft + slot, top + slot), false))
        buttons.add(Btn("Jump", wf - 100f * s, hf - 100f * s, 78f * s, null, true))
        buttons.add(Btn("Break", wf - 262f * s, hf - 100f * s, 60f * s, null, true))
        buttons.add(Btn("Place", wf - 100f * s, hf - 262f * s, 60f * s, null, true))
        buttons.add(Btn("Pause", wf - 248f * s, hf - 252f * s, 50f * s, null, true))
        joyRadius = 105f * s; joyCx = 150f * s; joyCy = hf - 150f * s
        if (joyPointer == -1) { joyX = joyCx; joyY = joyCy }
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val w = width.toFloat(); val h = height.toFloat()
        val state = act.gameState
        paint.style = Paint.Style.STROKE; paint.strokeWidth = 3f * s
        paint.color = 0xCC000000.toInt()
        canvas.drawLine(w / 2f - 18f * s, h / 2f, w / 2f + 18f * s, h / 2f, paint)
        canvas.drawLine(w / 2f, h / 2f - 18f * s, w / 2f, h / 2f + 18f * s, paint)
        paint.color = 0xEEFFFFFF.toInt()
        canvas.drawLine(w / 2f - 17f * s, h / 2f, w / 2f + 17f * s, h / 2f, paint)
        canvas.drawLine(w / 2f, h / 2f - 17f * s, w / 2f, h / 2f + 17f * s, paint)

        val bp = state?.breakProgress ?: 0f
        if (bp > 0f) {
            val bw = 200f * s; val bh = 14f * s; val left = w / 2f - bw / 2f; val top = h / 2f + 34f * s
            paint.style = Paint.Style.FILL; paint.color = 0xAA000000.toInt(); canvas.drawRect(left, top, left + bw, top + bh, paint)
            paint.color = 0xFFEEDD66.toInt(); canvas.drawRect(left, top, left + bw * bp.coerceIn(0f, 1f), top + bh, paint)
            paint.style = Paint.Style.STROKE; paint.color = Color.WHITE; paint.strokeWidth = 2f * s; canvas.drawRect(left, top, left + bw, top + bh, paint)
        }

        // Health / time / toasts
        if (state != null) {
            smallText.textSize = 28f * s; smallText.textAlign = Paint.Align.LEFT
            smallText.color = 0xFFFF8888.toInt(); canvas.drawText("❤ ${state.health.toInt()}", 20f * s, 44f * s, smallText)
            smallText.color = Color.WHITE; canvas.drawText("Day ${state.day}  ${if (state.isNight()) "Night" else "Day"}", 20f * s, 78f * s, smallText)
            var ty = 112f * s
            for ((msg, _) in state.toasts) { smallText.color = 0xFFFFFFAA.toInt(); canvas.drawText(msg, 20f * s, ty, smallText); ty += 30f * s }
        }

        paint.style = Paint.Style.FILL; paint.color = 0x44FFFFFF; canvas.drawCircle(joyCx, joyCy, joyRadius, paint)
        paint.style = Paint.Style.STROKE; paint.strokeWidth = 3f * s; paint.color = 0x88FFFFFF.toInt(); canvas.drawCircle(joyCx, joyCy, joyRadius, paint)
        paint.style = Paint.Style.FILL; paint.color = 0x99FFFFFF.toInt(); canvas.drawCircle(joyX, joyY, 46f * s, paint)

        for (b in buttons) {
            if (b.name.startsWith("slot")) {
                val idx = b.name.removePrefix("slot").toInt(); val r = b.rect!!; val sel = idx == (act.gameState?.selectedSlot ?: selectedSlot)
                paint.style = Paint.Style.FILL; paint.color = if (sel) 0x77FFFFFF else 0x66333333; canvas.drawRect(r, paint)
                paint.style = Paint.Style.STROKE; paint.strokeWidth = if (sel) 5f * s else 2f * s; paint.color = if (sel) Color.WHITE else 0xAAFFFFFF.toInt(); canvas.drawRect(r, paint)
                val st = act.gameState?.inventory?.getOrNull(idx)
                val blockId = if (st != null && st.key.startsWith("block:")) Blocks.byItemKey(st.key) else Blocks.AIR
                if (blockId != Blocks.AIR) {
                    paint.style = Paint.Style.FILL; paint.color = blockColor(blockId)
                    val inset = r.width() * 0.22f; canvas.drawRect(r.left + inset, r.top + inset, r.right - inset, r.bottom - inset, paint)
                } else if (st != null) {
                    smallText.textSize = r.width() * 0.18f; smallText.textAlign = Paint.Align.CENTER; smallText.color = Color.WHITE
                    canvas.drawText(st.key.take(4), r.centerX(), r.centerY(), smallText)
                }
                smallText.textSize = r.width() * 0.24f; smallText.textAlign = Paint.Align.LEFT; smallText.color = Color.WHITE
                canvas.drawText("${idx + 1}", r.left + 7f * s, r.top + smallText.textSize + 4f * s, smallText)
            } else if (b.round) {
                val down = pressed.contains(b.name)
                paint.style = Paint.Style.FILL; paint.color = if (down) 0xAA88CC88.toInt() else 0x77555555.toInt(); canvas.drawCircle(b.cx, b.cy, b.r, paint)
                paint.style = Paint.Style.STROKE; paint.strokeWidth = 3f * s; paint.color = 0xCCFFFFFF.toInt(); canvas.drawCircle(b.cx, b.cy, b.r, paint)
                val label = b.name; val size = if (b.name == "Jump") 26f * s else 20f * s
                textPaint.textSize = size; canvas.drawText(label, b.cx, b.cy + size * 0.35f, textPaint)
            } else {
                val r = b.rect!!; val down = pressed.contains(b.name)
                paint.style = Paint.Style.FILL; paint.color = if (down) 0xAA88CC88.toInt() else 0x88555555.toInt(); canvas.drawRoundRect(r, 18f * s, 18f * s, paint)
                paint.style = Paint.Style.STROKE; paint.strokeWidth = 3f * s; paint.color = 0xCCFFFFFF.toInt(); canvas.drawRoundRect(r, 18f * s, 18f * s, paint)
                textPaint.textSize = 24f * s; canvas.drawText("Bag", r.centerX(), r.centerY() + 8f * s, textPaint)
            }
        }
        invalidate()
    }

    private fun blockColor(id: Int): Int = when (id) {
        Blocks.MOSSTURF -> 0xFF5AA34A.toInt(); Blocks.LOAM -> 0xFF7A5333.toInt(); Blocks.SLATE -> 0xFF8A8A8A.toInt()
        Blocks.SAND -> 0xFFDCCB8A.toInt(); Blocks.WOOD, Blocks.FEN_LOG, Blocks.FROST_LOG -> 0xFF7A5A3A.toInt()
        Blocks.LEAVES, Blocks.FEN_LEAVES, Blocks.FROST_LEAVES -> 0xFF3E8A3A.toInt(); Blocks.PLANKS -> 0xFFB98B5A.toInt()
        Blocks.PEBBLE -> 0xFF7E7E7E.toInt(); Blocks.SNOW -> 0xFFEEF3F6.toInt(); Blocks.GLASS -> 0xFFAACCEE.toInt()
        Blocks.WATER -> 0xFF3F7FD0.toInt(); Blocks.TORCH -> 0xFFFFCC55.toInt(); else -> 0xFFAA66FF.toInt()
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (act.modal) return true
        val action = event.actionMasked; val idx = event.actionIndex; val id = event.getPointerId(idx)
        val x = event.getX(idx); val y = event.getY(idx)
        when (action) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                val btn = findButton(x, y)
                if (btn != null) {
                    pressed.add(btn.name); pointerButtons.put(id, btn.name)
                    when {
                        btn.name == "Break" -> { breakPointer = id; act.renderer.breaking = true }
                        btn.name == "Jump" -> act.renderer.jumpRequested = true
                        btn.name == "Place" -> act.renderer.placeRequested = true
                        btn.name == "Pause" -> act.togglePauseSettings()
                        btn.name == "Bag" -> act.toggleInventory()
                        btn.name.startsWith("slot") -> { val s = btn.name.removePrefix("slot").toInt(); act.renderer.selectedSlot = s; act.gameState?.selectedSlot = s; selectedSlot = s }
                    }
                } else if (x < width * 0.30f && y > height * 0.40f) { joyPointer = id; updateJoy(x, y) }
                else { act.renderer.addLook(0f, 0f); lookPointer = id; lookLastX = x; lookLastY = y }
            }
            MotionEvent.ACTION_MOVE -> {
                for (i in 0 until event.pointerCount) {
                    val pid = event.getPointerId(i); val pxp = event.getX(i); val pyp = event.getY(i)
                    if (pid == joyPointer) updateJoy(pxp, pyp)
                    if (pid == lookPointer) { act.renderer.addLook(pxp - lookLastX, pyp - lookLastY); lookLastX = pxp; lookLastY = pyp }
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_CANCEL -> {
                releasePointer(id)
                if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                    for (i in 0 until pointerButtons.size()) releasePointer(pointerButtons.keyAt(i))
                    pressed.clear(); pointerButtons.clear(); act.renderer.breaking = false; breakPointer = -1
                    joyPointer = -1; joyX = joyCx; joyY = joyCy; act.renderer.moveX = 0f; act.renderer.moveZ = 0f; lookPointer = -1
                }
            }
        }
        return true
    }

    private var lookPointer = -1; private var lookLastX = 0f; private var lookLastY = 0f
    private fun releasePointer(id: Int) {
        val name = pointerButtons.get(id)
        if (name != null) { pressed.remove(name); pointerButtons.remove(id); if (name == "Break" && id == breakPointer) { act.renderer.breaking = false; breakPointer = -1 } }
        if (id == joyPointer) { joyPointer = -1; joyX = joyCx; joyY = joyCy; act.renderer.moveX = 0f; act.renderer.moveZ = 0f }
        if (id == lookPointer) lookPointer = -1
    }

    private fun findButton(x: Float, y: Float): Btn? {
        for (b in buttons) if (b.round) { val dx = x - b.cx; val dy = y - b.cy; if (dx * dx + dy * dy <= b.r * b.r) return b }
        for (b in buttons) { val r = b.rect ?: continue; if (r.contains(x, y)) return b }
        return null
    }

    private fun updateJoy(x: Float, y: Float) {
        val dx = x - joyCx; val dy = y - joyCy; val d = hypot(dx.toDouble(), dy.toDouble()).toFloat(); val clamped = min(d, joyRadius)
        val nx = if (d > 0.001f) dx / d else 0f; val ny = if (d > 0.001f) dy / d else 0f
        joyX = joyCx + nx * clamped; joyY = joyCy + ny * clamped
        act.renderer.moveX = (nx * (clamped / joyRadius)).coerceIn(-1f, 1f)
        act.renderer.moveZ = (-ny * (clamped / joyRadius)).coerceIn(-1f, 1f)
    }
}
