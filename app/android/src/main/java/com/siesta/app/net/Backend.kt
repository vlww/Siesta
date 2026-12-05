package com.siesta.app.net

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/** HTTP + WebSocket client for the Siesta backend. No secrets live in the app: the backend holds every key. */
class Backend(baseUrl: String) {
    val base = baseUrl.trimEnd('/')
    private val http = OkHttpClient.Builder()
        .connectTimeout(5, TimeUnit.SECONDS).readTimeout(30, TimeUnit.SECONDS)
        .pingInterval(15, TimeUnit.SECONDS).build()
    private val json = "application/json".toMediaType()

    private suspend fun call(req: Request): JSONObject = withContext(Dispatchers.IO) {
        http.newCall(req).execute().use { r ->
            val body = r.body.string()
            if (!r.isSuccessful) error("HTTP ${r.code}: ${body.take(120)}")
            JSONObject(body)
        }
    }

    suspend fun get(path: String): JSONObject = call(Request.Builder().url(base + path).build())
    suspend fun post(path: String, body: JSONObject = JSONObject()): JSONObject =
        call(Request.Builder().url(base + path).post(body.toString().toRequestBody(json)).build())

    suspend fun me(hi: Int?) = get(if (hi != null) "/api/me?hi=$hi" else "/api/me?preview=july")
    suspend fun crew() = get("/api/crew")
    suspend fun heat(preview: Boolean) = get(if (preview) "/api/heat?preview=july" else "/api/heat")
    suspend fun sdkToken() = post("/api/sdk-token")
    suspend fun emergency(body: JSONObject) = post("/api/emergency", body)

    /** Recorded rides as minute heart-rate series: {"S2": [125.5, ...], ...}. */
    suspend fun rides(): Map<String, List<Double>> {
        val o = get("/api/rides")
        return o.keys().asSequence().associateWith { k ->
            val rows = o.getJSONArray(k)
            (0 until rows.length()).map { rows.getJSONArray(it).getDouble(2) }
        }
    }

    /** WS /ws/live as the phone. Incoming messages (state, alert, cleared) arrive on [messages]. */
    inner class Live(source: String) {
        private val _messages = MutableSharedFlow<JSONObject>(extraBufferCapacity = 128)
        val messages: SharedFlow<JSONObject> = _messages
        private val _connected = MutableStateFlow(false)
        val connected: StateFlow<Boolean> = _connected
        private val ws: WebSocket

        init {
            val url = base.replaceFirst("http", "ws") + "/ws/live?role=phone&source=$source"
            ws = http.newWebSocket(Request.Builder().url(url).build(), object : WebSocketListener() {
                override fun onOpen(webSocket: WebSocket, response: Response) { _connected.value = true }
                override fun onMessage(webSocket: WebSocket, text: String) {
                    runCatching { _messages.tryEmit(JSONObject(text)) }
                }
                override fun onClosed(webSocket: WebSocket, code: Int, reason: String) { _connected.value = false }
                override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { _connected.value = false }
            })
        }

        fun send(o: JSONObject) = ws.send(o.toString())
        fun close() = ws.close(1000, "bye")
    }
}
