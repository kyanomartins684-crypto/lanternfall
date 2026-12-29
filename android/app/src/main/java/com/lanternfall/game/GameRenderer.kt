package com.lanternfall.game

import android.opengl.GLES30
import android.opengl.GLSurfaceView
import android.opengl.GLUtils
import android.opengl.Matrix
import android.util.Log
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.IntBuffer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.round
import kotlin.math.sin
import kotlin.math.tan

class GameRenderer() : GLSurfaceView.Renderer {
    companion object {
        const val EYE_HEIGHT = 1.62f
        const val RADIUS = 3
        const val FOV_Y = 70f
        const val FOG_START = 30f
        const val FOG_END = 90f
        const val REACH = 5f
        val ZENITH_DAY = floatArrayOf(0.20f, 0.48f, 0.92f)
        val HORIZON_DAY = floatArrayOf(0.72f, 0.86f, 0.96f)
        val ZENITH_NIGHT = floatArrayOf(0.02f, 0.04f, 0.12f)
        val HORIZON_NIGHT = floatArrayOf(0.08f, 0.12f, 0.22f)
        val SUN_COLOR = floatArrayOf(1.0f, 0.88f, 0.58f)
        val SUN_DIR = floatArrayOf(0.45f, 0.40f, -0.80f)
    }

    var world: World? = null
    var state: GameState? = null

    private var terrainProg = 0
    private var skyProg = 0
    private var cloudProg = 0
    private var colorProg = 0
    private var colMVP = 0
    private var texId = 0
    private var skyVao = 0
    private var cloudVbo = 0
    private var cloudIbo = 0
    private var heldVbo = 0
    private var heldIbo = 0
    private var heldCount = 0
    private var heldSlot = -1
    private val identity = FloatArray(16).also { Matrix.setIdentityM(it, 0) }

    private var tMVP = 0; private var tView = 0; private var tFog = 0; private var tTex = 0
    private var sRight = 0; private var sUp = 0; private var sFwd = 0; private var sTan = 0; private var sAspect = 0
    private var sZenith = 0; private var sHorizon = 0; private var sSunDir = 0; private var sSunColor = 0
    private var cMVP = 0; private var cView = 0; private var cFog = 0

    @Volatile var px = 0.5f; @Volatile var py = 70f; @Volatile var pz = 0.5f
    @Volatile var yaw = 0.15f; @Volatile var pitch = -0.20f
    @Volatile var onGround = false

    @Volatile var moveX = 0f; @Volatile var moveZ = 0f
    private val lookLock = Any()
    private var lookDx = 0f; private var lookDy = 0f
    @Volatile var jumpRequested = false
    @Volatile var placeRequested = false

    @Volatile var sensitivity = 1f
    @Volatile var invertLook = false
    @Volatile var musicOn = true; @Volatile var soundOn = true

    @Volatile var selectedSlot = 0
    val hotbar = Blocks.hotbar.copyOf()
    val inventory = IntArray(27) { i -> if (i < Blocks.hotbar.size) Blocks.hotbar[i] else Blocks.AIR }

    @Volatile var paused = false
    @Volatile var breaking = false
    @Volatile var breakProgress = 0f
    private var breakTarget: Hit? = null

    private val proj = FloatArray(16)
    private val view = FloatArray(16)
    private val mvp = FloatArray(16)

    private var width = 1; private var height = 1
    private var aspect = 1f
    private var lastChunkX = Int.MIN_VALUE; private var lastChunkZ = Int.MIN_VALUE
    private var loggedFirstFrame = false
    private var frameCount = 0
    private var elapsed = 0f
    private var lastFrameNanos = 0L

    private data class Mesh(val vbo: Int, val ibo: Int, val count: Int)
    private val meshes = HashMap<Long, Mesh>()

    private val strideBytes = ChunkMesher.STRIDE * 4

    fun setSession(w: World, s: GameState) {
        world = w
        state = s
        px = s.px; py = s.eyeY(); pz = s.pz
        yaw = s.yaw; pitch = s.pitch
        selectedSlot = s.selectedSlot
        heldSlot = -1
        meshes.clear()
        lastChunkX = Int.MIN_VALUE; lastChunkZ = Int.MIN_VALUE
        loggedFirstFrame = false
    }

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthFunc(GLES30.GL_LESS)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
        GLES30.glCullFace(GLES30.GL_BACK)
        GLES30.glFrontFace(GLES30.GL_CCW)
        GLES30.glDisable(GLES30.GL_BLEND)

        val sl = kotlin.math.sqrt(SUN_DIR[0] * SUN_DIR[0] + SUN_DIR[1] * SUN_DIR[1] + SUN_DIR[2] * SUN_DIR[2])
        SUN_DIR[0] /= sl; SUN_DIR[1] /= sl; SUN_DIR[2] /= sl

        buildPrograms()
        buildTexture()

        val va = IntArray(1); GLES30.glGenVertexArrays(1, va, 0); skyVao = va[0]
        val cb = IntArray(2); GLES30.glGenBuffers(2, cb, 0); cloudVbo = cb[0]; cloudIbo = cb[1]
        val hb = IntArray(2); GLES30.glGenBuffers(2, hb, 0); heldVbo = hb[0]; heldIbo = hb[1]
        heldSlot = -1
    }

    private fun buildPrograms() {
        val terrainVS = """
            #version 300 es
            layout(location=0) in vec3 aPos;
            layout(location=1) in vec2 aUV;
            layout(location=2) in vec3 aColor;
            uniform mat4 uMVP;
            uniform mat4 uView;
            out vec2 vUV;
            out vec3 vColor;
            out float vFog;
            void main() {
                gl_Position = uMVP * vec4(aPos, 1.0);
                vUV = aUV;
                vColor = aColor;
                float dist = length((uView * vec4(aPos, 1.0)).xyz);
                vFog = clamp((dist - $FOG_START) / ($FOG_END - $FOG_START), 0.0, 1.0);
            }
        """.trimIndent()
        val terrainFS = """
            #version 300 es
            precision mediump float;
            in vec2 vUV;
            in vec3 vColor;
            in float vFog;
            uniform sampler2D uTex;
            uniform vec3 uFog;
            out vec4 fragColor;
            void main() {
                vec4 tex = texture(uTex, vUV);
                if (tex.a < 0.1) discard;
                vec3 c = tex.rgb * vColor;
                c = mix(c, uFog, vFog);
                fragColor = vec4(c, 1.0);
            }
        """.trimIndent()
        terrainProg = makeProgram(terrainVS, terrainFS)
        tMVP = GLES30.glGetUniformLocation(terrainProg, "uMVP")
        tView = GLES30.glGetUniformLocation(terrainProg, "uView")
        tFog = GLES30.glGetUniformLocation(terrainProg, "uFog")
        tTex = GLES30.glGetUniformLocation(terrainProg, "uTex")

        val skyVS = """
            #version 300 es
            out vec2 vNdc;
            void main() {
                vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2)) * 2.0 - 1.0;
                vNdc = p;
                gl_Position = vec4(p, 0.999, 1.0);
            }
        """.trimIndent()
        val skyFS = """
            #version 300 es
            precision highp float;
            in vec2 vNdc;
            uniform vec3 uRight, uUp, uFwd, uZenith, uHorizon, uSunDir, uSunColor;
            uniform float uTanHalfFov, uAspect;
            out vec4 fragColor;
            void main() {
                vec3 ray = normalize(uFwd + uRight * vNdc.x * uAspect * uTanHalfFov + uUp * vNdc.y * uTanHalfFov);
                vec3 col;
                if (ray.y >= 0.0) {
                    float t = clamp(ray.y, 0.0, 1.0);
                    col = mix(uHorizon, uZenith, pow(t, 0.55));
                } else {
                    col = uHorizon;
                }
                float s = max(dot(ray, normalize(uSunDir)), 0.0);
                col += uSunColor * pow(s, 350.0) * 0.85;
                col += uSunColor * pow(s, 24.0) * 0.20;
                float disc = smoothstep(0.99930, 0.99965, s);
                col = mix(col, uSunColor * 1.15, disc);
                fragColor = vec4(col, 1.0);
            }
        """.trimIndent()
        skyProg = makeProgram(skyVS, skyFS)
        sRight = GLES30.glGetUniformLocation(skyProg, "uRight")
        sUp = GLES30.glGetUniformLocation(skyProg, "uUp")
        sFwd = GLES30.glGetUniformLocation(skyProg, "uFwd")
        sTan = GLES30.glGetUniformLocation(skyProg, "uTanHalfFov")
        sAspect = GLES30.glGetUniformLocation(skyProg, "uAspect")
        sZenith = GLES30.glGetUniformLocation(skyProg, "uZenith")
        sHorizon = GLES30.glGetUniformLocation(skyProg, "uHorizon")
        sSunDir = GLES30.glGetUniformLocation(skyProg, "uSunDir")
        sSunColor = GLES30.glGetUniformLocation(skyProg, "uSunColor")

        val cloudVS = """
            #version 300 es
            layout(location=0) in vec3 aPos;
            layout(location=1) in vec4 aColor;
            uniform mat4 uMVP;
            uniform mat4 uView;
            out vec4 vColor;
            out float vFog;
            void main() {
                gl_Position = uMVP * vec4(aPos, 1.0);
                vColor = aColor;
                float dist = length((uView * vec4(aPos, 1.0)).xyz);
                vFog = clamp((dist - 40.0) / 160.0, 0.0, 1.0);
            }
        """.trimIndent()
        val cloudFS = """
            #version 300 es
            precision mediump float;
            in vec4 vColor;
            in float vFog;
            uniform vec3 uFog;
            out vec4 fragColor;
            void main() {
                vec3 c = mix(vColor.rgb, uFog, vFog * 0.85);
                fragColor = vec4(c, vColor.a * (1.0 - vFog * 0.6));
            }
        """.trimIndent()
        cloudProg = makeProgram(cloudVS, cloudFS)
        cMVP = GLES30.glGetUniformLocation(cloudProg, "uMVP")
        cView = GLES30.glGetUniformLocation(cloudProg, "uView")
        cFog = GLES30.glGetUniformLocation(cloudProg, "uFog")

        val colorVS = """
            #version 300 es
            layout(location=0) in vec3 aPos;
            layout(location=1) in vec4 aColor;
            uniform mat4 uMVP;
            out vec4 vColor;
            void main() {
                gl_Position = uMVP * vec4(aPos, 1.0);
                vColor = aColor;
            }
        """.trimIndent()
        val colorFS = """
            #version 300 es
            precision mediump float;
            in vec4 vColor;
            out vec4 fragColor;
            void main() { fragColor = vColor; }
        """.trimIndent()
        colorProg = makeProgram(colorVS, colorFS)
        colMVP = GLES30.glGetUniformLocation(colorProg, "uMVP")
    }

    private fun buildTexture() {
        val bmp = TextureAtlas.make()
        val t = IntArray(1)
        GLES30.glGenTextures(1, t, 0)
        texId = t[0]
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texId)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_NEAREST)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_NEAREST)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
        GLUtils.texImage2D(GLES30.GL_TEXTURE_2D, 0, bmp, 0)
        bmp.recycle()
    }

    private fun makeProgram(vs: String, fs: String): Int {
        val vsh = compileShader(GLES30.GL_VERTEX_SHADER, vs)
        val fsh = compileShader(GLES30.GL_FRAGMENT_SHADER, fs)
        val p = GLES30.glCreateProgram()
        GLES30.glAttachShader(p, vsh)
        GLES30.glAttachShader(p, fsh)
        GLES30.glLinkProgram(p)
        val link = IntArray(1)
        GLES30.glGetProgramiv(p, GLES30.GL_LINK_STATUS, link, 0)
        if (link[0] == 0) Log.e("Lanternfall", "Link error: " + GLES30.glGetProgramInfoLog(p))
        GLES30.glDeleteShader(vsh)
        GLES30.glDeleteShader(fsh)
        return p
    }

    private fun compileShader(type: Int, src: String): Int {
        val s = GLES30.glCreateShader(type)
        GLES30.glShaderSource(s, src)
        GLES30.glCompileShader(s)
        val st = IntArray(1)
        GLES30.glGetShaderiv(s, GLES30.GL_COMPILE_STATUS, st, 0)
        if (st[0] == 0) Log.e("Lanternfall", "Shader error: " + GLES30.glGetShaderInfoLog(s))
        return s
    }

    override fun onSurfaceChanged(gl: GL10?, w: Int, h: Int) {
        width = max(1, w); height = max(1, h)
        aspect = width.toFloat() / height.toFloat()
        GLES30.glViewport(0, 0, width, height)
        Matrix.perspectiveM(proj, 0, FOV_Y, aspect, 0.1f, 320f)
        lastFrameNanos = 0L
    }

    override fun onDrawFrame(gl: GL10?) {
        val now = System.nanoTime()
        val dt = if (lastFrameNanos == 0L) 1f / 60f else ((now - lastFrameNanos) / 1_000_000_000.0).toFloat().coerceIn(0.001f, 0.05f)
        lastFrameNanos = now
        elapsed += dt
        step(dt)

        val s = state
        if (s != null) {
            px = s.px; py = s.eyeY(); pz = s.pz
            yaw = s.yaw; pitch = s.pitch
            selectedSlot = s.selectedSlot
            hotbar.indices.forEach { i -> hotbar[i] = if (i < s.inventory.size) (s.inventory[i]?.let { if (it.key.startsWith("block:")) Blocks.byItemKey(it.key) else Blocks.AIR } ?: Blocks.AIR) else Blocks.AIR }
            breakProgress = s.breakProgress
        }

        val w = world
        if (w == null) {
            val hor = lerp3(HORIZON_NIGHT, HORIZON_DAY, 0.8f)
            GLES30.glClearColor(hor[0], hor[1], hor[2], 1f)
            GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)
            return
        }
        val cx = floorDiv(floor(px).toInt(), w.chunkSize)
        val cz = floorDiv(floor(pz).toInt(), w.chunkSize)
        if (cx != lastChunkX || cz != lastChunkZ) {
            rebuildAround(cx, cz)
            lastChunkX = cx; lastChunkZ = cz
        }
        // Rebuild chunks changed by mining or building, plus their neighbours.
        synchronized(w) {
            if (w.changedChunks.isNotEmpty()) {
                val keys = w.changedChunks.toSet()
                w.changedChunks.clear()
                for (k in keys) {
                    val ccx = (k and 0xFFFFFFFFL).toInt()
                    val ccz = ((k ushr 32) and 0xFFFFFFFFL).toInt()
                    if (abs(ccx - cx) > RADIUS || abs(ccz - cz) > RADIUS) continue
                    for (dd in 0 until 5) {
                        val nx = ccx + (if (dd == 1) 1 else if (dd == 2) -1 else 0)
                        val nz = ccz + (if (dd == 3) 1 else if (dd == 4) -1 else 0)
                        val nk = key(nx, nz)
                        val old = meshes.remove(nk)
                        if (old != null) {
                            GLES30.glDeleteBuffers(1, intArrayOf(old.vbo), 0)
                            GLES30.glDeleteBuffers(1, intArrayOf(old.ibo), 0)
                        }
                        if (abs(nx - cx) <= RADIUS && abs(nz - cz) <= RADIUS) buildChunkMesh(nx, nz)
                    }
                }
            }
        }

        val dl = s?.daylight() ?: 0.8f
        val zenith = lerp3(ZENITH_NIGHT, ZENITH_DAY, dl)
        val horizon = lerp3(HORIZON_NIGHT, HORIZON_DAY, dl)

        GLES30.glClearColor(horizon[0], horizon[1], horizon[2], 1f)
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)

        val cp = cos(pitch); val sp = sin(pitch)
        val cy = cos(yaw); val sy = sin(yaw)
        val fx = -sy * cp; val fy = sp; val fz = -cy * cp

        Matrix.setIdentityM(view, 0)
        Matrix.setLookAtM(view, 0, px, py, pz, px + fx, py + fy, pz + fz, 0f, 1f, 0f)
        Matrix.multiplyMM(mvp, 0, proj, 0, view, 0)

        drawSky(cy, sy, sp, cp, fx, fy, fz, zenith, horizon)

        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthMask(true)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glUseProgram(terrainProg)
        GLES30.glUniformMatrix4fv(tMVP, 1, false, mvp, 0)
        GLES30.glUniformMatrix4fv(tView, 1, false, view, 0)
        GLES30.glUniform3f(tFog, horizon[0], horizon[1], horizon[2])
        GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texId)
        GLES30.glUniform1i(tTex, 0)

        var drawn = 0
        for ((_, m) in meshes) {
            if (m.count == 0) continue
            GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, m.vbo)
            GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, m.ibo)
            GLES30.glEnableVertexAttribArray(0)
            GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, strideBytes, 0)
            GLES30.glEnableVertexAttribArray(1)
            GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, strideBytes, 12)
            GLES30.glEnableVertexAttribArray(2)
            GLES30.glVertexAttribPointer(2, 3, GLES30.GL_FLOAT, false, strideBytes, 20)
            GLES30.glDrawElements(GLES30.GL_TRIANGLES, m.count, GLES30.GL_UNSIGNED_INT, 0)
            drawn += m.count
        }

        drawMobs()
        if (s?.thirdPerson == true) drawAvatar()
        drawPlacementPreview()

        drawClouds()
        drawHeldItem()

        if (!loggedFirstFrame) {
            loggedFirstFrame = true
            Log.i("Lanternfall", "First frame. pos=${px},${py},${pz} drawn=$drawn meshes=${meshes.size}")
        }
        if (frameCount++ % 120 == 0) {
            Log.i("Lanternfall", "drawn=$drawn meshes=${meshes.size} pos=${px.toInt()},${py.toInt()},${pz.toInt()}")
        }
    }

    private fun lerp3(a: FloatArray, b: FloatArray, t: Float): FloatArray {
        val tt = t.coerceIn(0f, 1f)
        return floatArrayOf(a[0] + (b[0] - a[0]) * tt, a[1] + (b[1] - a[1]) * tt, a[2] + (b[2] - a[2]) * tt)
    }

    private fun drawSky(cy: Float, sy: Float, sp: Float, cp: Float, fx: Float, fy: Float, fz: Float, zenith: FloatArray, horizon: FloatArray) {
        GLES30.glDisable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthMask(false)
        GLES30.glDisable(GLES30.GL_CULL_FACE)
        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glUseProgram(skyProg)
        GLES30.glUniform3f(sRight, cy, 0f, -sy)
        GLES30.glUniform3f(sUp, sy * sp, cp, cy * sp)
        GLES30.glUniform3f(sFwd, fx, fy, fz)
        GLES30.glUniform1f(sTan, tan(Math.toRadians((FOV_Y / 2).toDouble())).toFloat())
        GLES30.glUniform1f(sAspect, aspect)
        GLES30.glUniform3f(sZenith, zenith[0], zenith[1], zenith[2])
        GLES30.glUniform3f(sHorizon, horizon[0], horizon[1], horizon[2])
        GLES30.glUniform3f(sSunDir, SUN_DIR[0], SUN_DIR[1], SUN_DIR[2])
        GLES30.glUniform3f(sSunColor, SUN_COLOR[0], SUN_COLOR[1], SUN_COLOR[2])
        GLES30.glBindVertexArray(skyVao)
        GLES30.glDrawArrays(GLES30.GL_TRIANGLES, 0, 3)
        GLES30.glBindVertexArray(0)
        GLES30.glDepthMask(true)
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
    }

    private fun drawMobs() {
        val s = state ?: return
        val v = FloatList(2048)
        val ix = IntList(1024)
        for (m in s.mobs) {
            val k = Mobs.KINDS[m.kind]
            val col = when (m.kind) {
                Mobs.PUFFRAM -> floatArrayOf(0.9f, 0.78f, 0.55f)
                Mobs.MOSSHOG -> floatArrayOf(0.45f, 0.62f, 0.30f)
                Mobs.LANTERNFLY -> floatArrayOf(0.95f, 0.9f, 0.4f)
                Mobs.HOLLOWLING -> floatArrayOf(0.35f, 0.30f, 0.45f)
                Mobs.MIREJAW -> floatArrayOf(0.30f, 0.40f, 0.32f)
                Mobs.GLOOM_MOTH -> floatArrayOf(0.55f, 0.45f, 0.70f)
                Mobs.SHARDBACK -> floatArrayOf(0.55f, 0.58f, 0.62f)
                Mobs.RIMEWIGHT -> floatArrayOf(0.85f, 0.90f, 0.95f)
                Mobs.CINDER_OX -> floatArrayOf(0.55f, 0.30f, 0.22f)
                else -> floatArrayOf(0.7f, 0.7f, 0.7f)
            }
            val legSwing = if (m.moving) (kotlin.math.sin(m.phase.toDouble()) * 0.18f).toFloat() else 0f
            val hw = k.halfWidth; val h = k.height
            // Body.
            appendColoredBox(v, ix, m.x, m.y + h * 0.55f, m.z, hw * 2f, h * 0.55f, hw * 2f, col, m.yaw)
            // Head.
            appendColoredBox(v, ix, m.x + kotlin.math.sin(m.yaw) * hw * 0.6f, m.y + h * 0.95f, m.z + (-kotlin.math.cos(m.yaw)) * hw * 0.6f, hw * 1.4f, h * 0.35f, hw * 1.4f, col, m.yaw)
            // Four legs.
            for (li in 0 until 4) {
                val lx = (if (li % 2 == 0) -1f else 1f) * hw * 0.6f
                val lz = (if (li < 2) -1f else 1f) * hw * 0.6f
                val swing = if (li % 2 == 0) legSwing else -legSwing
                appendColoredBox(v, ix, m.x + lx * kotlin.math.cos(m.yaw) - lz * kotlin.math.sin(m.yaw), m.y + h * 0.12f + swing * 0.05f, m.z + lx * kotlin.math.sin(m.yaw) + lz * kotlin.math.cos(m.yaw), hw * 0.35f, h * 0.24f, hw * 0.35f, col, m.yaw)
            }
        }
        if (ix.size == 0) return
        drawTransientBoxes(v, ix)
    }

    private fun drawAvatar() {
        val s = state ?: return
        val a = s.avatar
        val skin = a.skin; val hair = a.hair; val shirt = a.shirt; val trouser = a.trouser
        val px = s.px; val py = s.py; val pz = s.pz
        val yaw = s.yaw
        val v = FloatList(2048)
        val ix = IntList(1024)
        val h = 1.8f
        // Legs.
        appendColoredBox(v, ix, px - 0.12f * cos(yaw), py + 0.45f, pz - 0.12f * sin(yaw), 0.35f, 0.9f, 0.35f, trouser, yaw)
        appendColoredBox(v, ix, px + 0.12f * cos(yaw), py + 0.45f, pz + 0.12f * sin(yaw), 0.35f, 0.9f, 0.35f, trouser, yaw)
        // Body.
        appendColoredBox(v, ix, px, py + 1.15f, pz, 0.62f, 0.7f, 0.34f, shirt, yaw)
        // Arms.
        appendColoredBox(v, ix, px - 0.42f * cos(yaw), py + 1.15f, pz - 0.42f * sin(yaw), 0.28f, 0.65f, 0.28f, shirt, yaw)
        appendColoredBox(v, ix, px + 0.42f * cos(yaw), py + 1.15f, pz + 0.42f * sin(yaw), 0.28f, 0.65f, 0.28f, shirt, yaw)
        // Head.
        appendColoredBox(v, ix, px, py + 1.65f, pz, 0.42f, 0.42f, 0.42f, skin, yaw)
        // Hair.
        if (a.hairStyle != 0) {
            appendColoredBox(v, ix, px, py + 1.78f, pz, 0.46f, 0.18f, 0.46f, hair, yaw)
        }
        drawTransientBoxes(v, ix)
    }

    private fun drawPlacementPreview() {
        val s = state ?: return
        val hit = s.lookTarget ?: return
        val id = s.selectedStack()?.let { if (it.key.startsWith("block:")) Blocks.byItemKey(it.key) else Blocks.AIR } ?: Blocks.AIR
        if (id == Blocks.AIR) return
        val tx = hit.x + hit.nx; val ty = hit.y + hit.ny; val tz = hit.z + hit.nz
        val v = FloatList(256)
        val e = 0.003f
        val x0 = tx + e; val y0 = ty + e; val z0 = tz + e
        val x1 = tx + 1f - e; val y1 = ty + 1f - e; val z1 = tz + 1f - e
        val edges = intArrayOf(0, 1, 1, 3, 3, 2, 2, 0, 4, 5, 5, 7, 7, 6, 6, 4, 0, 4, 1, 5, 2, 6, 3, 7)
        fun pt(x: Float, y: Float, z: Float) {
            v.add(x); v.add(y); v.add(z); v.add(0.08f); v.add(0.08f); v.add(0.08f); v.add(0.75f)
        }
        for (i in edges.indices step 2) {
            val a = edges[i]; val b = edges[i + 1]
            pt(if (a and 1 != 0) x1 else x0, if (a and 2 != 0) y1 else y0, if (a and 4 != 0) z1 else z0)
            pt(if (b and 1 != 0) x1 else x0, if (b and 2 != 0) y1 else y0, if (b and 4 != 0) z1 else z0)
        }
        val vArray = v.toArray()
        val vbuf: FloatBuffer = ByteBuffer.allocateDirect(vArray.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        vbuf.put(vArray); vbuf.flip()
        val tmp = IntArray(1); GLES30.glGenBuffers(1, tmp, 0)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, tmp[0])
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, vArray.size * 4, vbuf, GLES30.GL_STREAM_DRAW)
        GLES30.glUseProgram(colorProg)
        GLES30.glUniformMatrix4fv(colMVP, 1, false, mvp, 0)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 28, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 4, GLES30.GL_FLOAT, false, 28, 12)
        GLES30.glDisable(GLES30.GL_CULL_FACE)
        GLES30.glLineWidth(3f)
        GLES30.glDrawArrays(GLES30.GL_LINES, 0, vArray.size / 7)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
        GLES30.glDeleteBuffers(1, tmp, 0)
    }

    private fun appendColoredBox(v: FloatList, ix: IntList, cx: Float, cyBox: Float, cz: Float, sx: Float, sy: Float, sz: Float, color: FloatArray, yaw: Float) {
        val cosY = cos(yaw); val sinY = sin(yaw)
        for (f in 0 until 6) {
            val shade = ChunkMesher.SHADE[f]
            val base = v.size / 7
            for (i in 0 until 4) {
                val p = ChunkMesher.boxCorners(f, i)
                val lx = (p[0] - 0.5f) * sx
                val ly = (p[1] - 0.5f) * sy
                val lz = (p[2] - 0.5f) * sz
                val rx = lx * cosY + lz * sinY
                val rz = -lx * sinY + lz * cosY
                v.add(cx + rx)
                v.add(cyBox + ly)
                v.add(cz + rz)
                v.add(color[0] * shade)
                v.add(color[1] * shade)
                v.add(color[2] * shade)
                v.add(1f)
            }
            ix.add(base); ix.add(base + 1); ix.add(base + 2)
            ix.add(base); ix.add(base + 2); ix.add(base + 3)
        }
    }

    private fun drawTransientBoxes(v: FloatList, ix: IntList) {
        if (ix.size == 0) return
        val vArray = v.toArray(); val iArray = ix.toArray()
        val vbuf: FloatBuffer = ByteBuffer.allocateDirect(vArray.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        vbuf.put(vArray); vbuf.flip()
        val ibuf: IntBuffer = ByteBuffer.allocateDirect(iArray.size * 4).order(ByteOrder.nativeOrder()).asIntBuffer()
        ibuf.put(iArray); ibuf.flip()
        GLES30.glDisable(GLES30.GL_CULL_FACE)
        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glUseProgram(colorProg)
        GLES30.glUniformMatrix4fv(colMVP, 1, false, mvp, 0)
        val tmp = IntArray(1); GLES30.glGenBuffers(1, tmp, 0)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, tmp[0])
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, vArray.size * 4, vbuf, GLES30.GL_STREAM_DRAW)
        val tmpI = IntArray(1); GLES30.glGenBuffers(1, tmpI, 0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, tmpI[0])
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, iArray.size * 4, ibuf, GLES30.GL_STREAM_DRAW)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 7 * 4, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 4, GLES30.GL_FLOAT, false, 7 * 4, 12)
        GLES30.glDisableVertexAttribArray(2)
        GLES30.glDrawElements(GLES30.GL_TRIANGLES, iArray.size, GLES30.GL_UNSIGNED_INT, 0)
        GLES30.glDeleteBuffers(1, tmp, 0)
        GLES30.glDeleteBuffers(1, tmpI, 0)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
    }

    private fun drawClouds() {
        val v = FloatList(4096)
        val ix = IntList(2048)
        val baseX = round(px / 96f) * 96f
        val baseZ = round(pz / 96f) * 96f
        for (i in 0 until 9) {
            val fx = ((i * 37) % 23 - 11).toFloat()
            val fz = ((i * 53) % 29 - 14).toFloat()
            val cx = baseX + fx * 9f + elapsed * 0.6f
            val cz = baseZ + fz * 9f
            val cy = 110f + ((i * 7) % 5) * 4f
            appendCloudBox(v, ix, cx, cy, cz, 24f + (i % 3) * 8f, 2.6f, 12f)
            appendCloudBox(v, ix, cx + 7f, cy + 2f, cz, 13f, 2.2f, 9f)
        }
        if (ix.size == 0) return
        val vArray = v.toArray(); val iArray = ix.toArray()
        val vbuf: FloatBuffer = ByteBuffer.allocateDirect(vArray.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        vbuf.put(vArray); vbuf.flip()
        val ibuf: IntBuffer = ByteBuffer.allocateDirect(iArray.size * 4).order(ByteOrder.nativeOrder()).asIntBuffer()
        ibuf.put(iArray); ibuf.flip()
        GLES30.glUseProgram(cloudProg)
        GLES30.glUniformMatrix4fv(cMVP, 1, false, mvp, 0)
        GLES30.glUniformMatrix4fv(cView, 1, false, view, 0)
        GLES30.glUniform3f(cFog, HORIZON_DAY[0], HORIZON_DAY[1], HORIZON_DAY[2])
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, cloudVbo)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, vArray.size * 4, vbuf, GLES30.GL_STREAM_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, cloudIbo)
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, iArray.size * 4, ibuf, GLES30.GL_STREAM_DRAW)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 7 * 4, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 4, GLES30.GL_FLOAT, false, 7 * 4, 12)
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE_MINUS_SRC_ALPHA)
        GLES30.glDepthMask(false)
        GLES30.glDrawElements(GLES30.GL_TRIANGLES, iArray.size, GLES30.GL_UNSIGNED_INT, 0)
        GLES30.glDepthMask(true)
        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glDisableVertexAttribArray(1)
    }

    private fun appendCloudBox(v: FloatList, ix: IntList, cx: Float, cy: Float, cz: Float, sx: Float, sy: Float, sz: Float) {
        for (f in 0 until 6) {
            val base = v.size / 7
            for (i in 0 until 4) {
                val p = ChunkMesher.boxCorners(f, i)
                v.add(cx + (p[0] - 0.5f) * sx)
                v.add(cy + (p[1] - 0.5f) * sy)
                v.add(cz + (p[2] - 0.5f) * sz)
                v.add(0.95f); v.add(0.97f); v.add(1.0f); v.add(0.78f)
            }
            ix.add(base); ix.add(base + 1); ix.add(base + 2)
            ix.add(base); ix.add(base + 2); ix.add(base + 3)
        }
    }

    private fun drawHeldItem() {
        val slot = selectedSlot
        if (slot != heldSlot) { heldSlot = slot; rebuildHeldItem() }
        if (heldCount == 0) return
        GLES30.glDisable(GLES30.GL_DEPTH_TEST)
        GLES30.glDisable(GLES30.GL_CULL_FACE)
        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glUseProgram(terrainProg)
        GLES30.glUniformMatrix4fv(tMVP, 1, false, identity, 0)
        GLES30.glUniformMatrix4fv(tView, 1, false, identity, 0)
        GLES30.glUniform3f(tFog, HORIZON_DAY[0], HORIZON_DAY[1], HORIZON_DAY[2])
        GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texId)
        GLES30.glUniform1i(tTex, 0)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, heldVbo)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, heldIbo)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, strideBytes, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, strideBytes, 12)
        GLES30.glEnableVertexAttribArray(2)
        GLES30.glVertexAttribPointer(2, 3, GLES30.GL_FLOAT, false, strideBytes, 20)
        GLES30.glDrawElements(GLES30.GL_TRIANGLES, heldCount, GLES30.GL_UNSIGNED_INT, 0)
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
    }

    private fun rebuildHeldItem() {
        val id = hotbar.getOrElse(selectedSlot) { Blocks.AIR }
        if (id == Blocks.AIR) { heldCount = 0; return }
        val def = Blocks.def(id)
        val v = FloatList(256)
        val ix = IntList(64)
        val tileU = Blocks.TILE.toFloat() / Blocks.ATLAS_W
        val tileV = Blocks.TILE.toFloat() / Blocks.ATLAS_H
        val scale = 0.34f
        val cx = 0.80f
        val cy = 0.50f
        val ay = 0.62f
        val ax = 0.42f
        val cosY = cos(ay); val sinY = sin(ay)
        val cosX = cos(ax); val sinX = sin(ax)
        for (f in 0 until 6) {
            val tile = when (f) { 2 -> def.top; 3 -> def.bottom; else -> def.side }
            val u0 = ((tile % Blocks.COLS) * Blocks.TILE).toFloat() / Blocks.ATLAS_W
            val v0 = ((tile / Blocks.COLS) * Blocks.TILE).toFloat() / Blocks.ATLAS_H
            val du = tileU * 0.02f; val dv = tileV * 0.02f
            val uu0 = u0 + du; val vv0 = v0 + dv
            val uu1 = u0 + tileU - du; val vv1 = v0 + tileV - dv
            val uvs = floatArrayOf(uu0, vv0, uu1, vv0, uu1, vv1, uu0, vv1)
            val uvIdx = ChunkMesher.UV_CORNERS[f]
            val shade = ChunkMesher.SHADE[f]
            val base = v.size / ChunkMesher.STRIDE
            for (i in 0 until 4) {
                val p = ChunkMesher.boxCorners(f, i)
                val lx = p[0] - 0.5f; val ly = p[1] - 0.5f; val lz = p[2] - 0.5f
                val y1 = ly * cosX - lz * sinX
                val z1 = ly * sinX + lz * cosX
                val x2 = lx * cosY + z1 * sinY
                v.add(cx + x2 * scale); v.add(cy + y1 * scale); v.add(0f)
                v.add(uvs[uvIdx[i] * 2]); v.add(uvs[uvIdx[i] * 2 + 1])
                v.add(shade); v.add(shade); v.add(shade)
            }
            ix.add(base); ix.add(base + 1); ix.add(base + 2)
            ix.add(base); ix.add(base + 2); ix.add(base + 3)
        }
        val vArray = v.toArray(); val iArray = ix.toArray()
        val vbuf: FloatBuffer = ByteBuffer.allocateDirect(vArray.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        vbuf.put(vArray); vbuf.flip()
        val ibuf: IntBuffer = ByteBuffer.allocateDirect(iArray.size * 4).order(ByteOrder.nativeOrder()).asIntBuffer()
        ibuf.put(iArray); ibuf.flip()
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, heldVbo)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, vArray.size * 4, vbuf, GLES30.GL_STATIC_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, heldIbo)
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, iArray.size * 4, ibuf, GLES30.GL_STATIC_DRAW)
        heldCount = iArray.size
    }

    fun addLook(dx: Float, dy: Float) {
        synchronized(lookLock) { lookDx += dx; lookDy += dy }
    }

    private fun step(dt: Float) {
        val ldx: Float; val ldy: Float
        synchronized(lookLock) { ldx = lookDx; ldy = lookDy; lookDx = 0f; lookDy = 0f }
        val s = state
        if (s != null) {
            s.addLook(ldx * sensitivity, ldy * sensitivity * (if (invertLook) -1f else 1f))
            s.moveX = moveX
            s.moveZ = moveZ
            s.jumpQueued = jumpRequested
            s.breakHeld = breaking
            s.placeQueued = placeRequested
            placeRequested = false
            jumpRequested = false
            s.paused = paused
            s.step(dt)
            s.selectedSlot = selectedSlot
            if (paused) {
                moveX = 0f; moveZ = 0f; breaking = false
            }
        }
    }

    private fun rebuildAround(cx: Int, cz: Int) {
        for (dx in -RADIUS..RADIUS) for (dz in -RADIUS..RADIUS) {
            val k = key(cx + dx, cz + dz)
            if (!meshes.containsKey(k)) buildChunkMesh(cx + dx, cz + dz)
        }
        val it = meshes.entries.iterator()
        while (it.hasNext()) {
            val e = it.next()
            val ccx = (e.key and 0xFFFFFFFFL).toInt()
            val ccz = ((e.key ushr 32) and 0xFFFFFFFFL).toInt()
            if (abs(ccx - cx) > RADIUS + 1 || abs(ccz - cz) > RADIUS + 1) {
                GLES30.glDeleteBuffers(1, intArrayOf(e.value.vbo), 0)
                GLES30.glDeleteBuffers(1, intArrayOf(e.value.ibo), 0)
                it.remove()
            }
        }
    }

    private fun buildChunkMesh(cx: Int, cz: Int) {
        val w = world ?: return
        val data = ChunkMesher.build(w, cx, cz)
        val vbo = IntArray(1); val ibo = IntArray(1)
        GLES30.glGenBuffers(1, vbo, 0); GLES30.glGenBuffers(1, ibo, 0)
        val vbuf: FloatBuffer = ByteBuffer.allocateDirect(data.vertices.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        vbuf.put(data.vertices); vbuf.flip()
        val ibuf: IntBuffer = ByteBuffer.allocateDirect(data.indices.size * 4).order(ByteOrder.nativeOrder()).asIntBuffer()
        ibuf.put(data.indices); ibuf.flip()
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, vbo[0])
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, data.vertices.size * 4, vbuf, GLES30.GL_STATIC_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, ibo[0])
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, data.indices.size * 4, ibuf, GLES30.GL_STATIC_DRAW)
        meshes[key(cx, cz)] = Mesh(vbo[0], ibo[0], data.indices.size)
    }

    private fun floorDiv(a: Int, b: Int): Int = (a - (if (a < 0) b - 1 else 0)) / b
    private fun key(cx: Int, cz: Int): Long = (cx.toLong() and 0xFFFFFFFFL) or ((cz.toLong() and 0xFFFFFFFFL) shl 32)

    data class Hit(val x: Int, val y: Int, val z: Int, val nx: Int, val ny: Int, val nz: Int)
}
