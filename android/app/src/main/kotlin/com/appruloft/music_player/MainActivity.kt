package com.appruloft.music_player

import android.Manifest
import android.content.ComponentName
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.documentfile.provider.DocumentFile
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import com.google.common.util.concurrent.MoreExecutors
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.appruloft.music_player/audio"
        private const val EVENT_CHANNEL = "com.appruloft.music_player/audio_events"
        private const val REQ_AUDIO_PERMISSION = 4101
        private const val REQ_PICK_FILES = 4102
        private const val REQ_PICK_FOLDER = 4103
        private const val PREFS_NAME = "my_music_player_prefs"
        private const val KEY_FAVORITES = "favorite_ids"
        private const val KEY_IMPORTED = "imported_uris"
    }

    private val ioExecutor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPickerResult: MethodChannel.Result? = null

    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var mediaController: MediaController? = null
    private var currentQueueIds: List<String> = emptyList()

    private val positionTicker = object : Runnable {
        override fun run() {
            emitPlayerState()
            val playing = mediaController?.isPlaying == true
            mainHandler.postDelayed(this, if (playing) 350L else 1200L)
        }
    }

    private val playerListener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) = emitPlayerState()
        override fun onPlaybackStateChanged(playbackState: Int) = emitPlayerState()
        override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) = emitPlayerState()
        override fun onShuffleModeEnabledChanged(shuffleModeEnabled: Boolean) = emitPlayerState()
        override fun onRepeatModeChanged(repeatMode: Int) = emitPlayerState()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
    }

    override fun onStart() {
        super.onStart()
        connectController()
    }

    override fun onStop() {
        mainHandler.removeCallbacks(positionTicker)
        super.onStop()
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(positionTicker)
        pendingPermissionResult = null
        pendingPickerResult = null
        eventSink = null
        mediaController?.removeListener(playerListener)
        controllerFuture?.let { MediaController.releaseFuture(it) }
        controllerFuture = null
        mediaController = null
        ioExecutor.shutdown()
        super.onDestroy()
    }

    private fun connectController() {
        if (controllerFuture != null) return
        val sessionToken = SessionToken(this, ComponentName(this, AudioPlaybackService::class.java))
        controllerFuture = MediaController.Builder(this, sessionToken).buildAsync()
        controllerFuture?.addListener({
            try {
                val controller = controllerFuture?.get()
                mediaController = controller
                controller?.addListener(playerListener)
                mainHandler.removeCallbacks(positionTicker)
                mainHandler.post(positionTicker)
                emitPlayerState()
            } catch (_: Exception) {
                // Service may not be ready yet; retry on next user action
            }
        }, MoreExecutors.directExecutor())
    }

    private fun withController(action: (MediaController) -> Unit) {
        val current = mediaController
        if (current != null) {
            action(current)
            return
        }
        val sessionToken = SessionToken(this, ComponentName(this, AudioPlaybackService::class.java))
        val future = MediaController.Builder(this, sessionToken).buildAsync()
        controllerFuture = future
        future.addListener({
            try {
                val controller = future.get()
                mediaController = controller
                controller.addListener(playerListener)
                mainHandler.removeCallbacks(positionTicker)
                mainHandler.post(positionTicker)
                action(controller)
            } catch (_: Exception) {
            }
        }, MoreExecutors.directExecutor())
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    emitPlayerState()
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkPermission" -> result.success(hasAudioPermission())
                    "requestPermission" -> requestAudioPermissions(result)
                    "scanAudio" -> scanDeviceAudio(result)
                    "pickAudioFiles" -> launchFilePicker(result)
                    "pickFolder" -> launchFolderPicker(result)
                    "getImportedTracks" -> loadImportedTracks(result)
                    "removeImportedTrack" -> removeImportedTrack(call, result)
                    "getAlbumArt" -> loadAlbumArt(call, result)
                    "setQueueAndPlay" -> handleSetQueueAndPlay(call, result)
                    "play" -> {
                        withController { it.play() }
                        result.success(true)
                    }
                    "pause" -> {
                        withController { it.pause() }
                        result.success(true)
                    }
                    "togglePlayPause" -> {
                        withController { if (it.isPlaying) it.pause() else it.play() }
                        result.success(true)
                    }
                    "seekTo" -> {
                        val pos = (call.argument<Number>("positionMs") ?: 0L).toLong()
                        withController { it.seekTo(pos) }
                        result.success(true)
                    }
                    "next" -> {
                        withController {
                            if (it.hasNextMediaItem()) it.seekToNextMediaItem()
                        }
                        result.success(true)
                    }
                    "previous" -> {
                        withController {
                            if (it.currentPosition > 3000L) it.seekTo(0L)
                            else if (it.hasPreviousMediaItem()) it.seekToPreviousMediaItem()
                        }
                        result.success(true)
                    }
                    "setShuffle" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        withController { it.shuffleModeEnabled = enabled }
                        result.success(true)
                    }
                    "setRepeatMode" -> {
                        val mode = call.argument<Int>("mode") ?: 0
                        val playerMode = when (mode) {
                            1 -> Player.REPEAT_MODE_ALL
                            2 -> Player.REPEAT_MODE_ONE
                            else -> Player.REPEAT_MODE_OFF
                        }
                        withController { it.repeatMode = playerMode }
                        result.success(true)
                    }
                    "setSpeed" -> {
                        val speed = (call.argument<Number>("speed") ?: 1.0).toFloat()
                        withController { it.setPlaybackSpeed(speed) }
                        result.success(true)
                    }
                    "stop" -> {
                        withController { it.stop() }
                        result.success(true)
                    }
                    "getState" -> result.success(buildPlayerStateMap())
                    "getFavorites" -> {
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        val favs = prefs.getStringSet(KEY_FAVORITES, emptySet())?.toList() ?: emptyList()
                        result.success(favs)
                    }
                    "setFavorites" -> {
                        val ids = call.argument<List<String>>("ids") ?: emptyList()
                        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            .edit()
                            .putStringSet(KEY_FAVORITES, ids.toSet())
                            .apply()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requiredAudioPermission(): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
    }

    private fun hasAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(this, requiredAudioPermission()) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun requestAudioPermissions(result: MethodChannel.Result) {
        if (hasAudioPermission()) {
            result.success(true)
            return
        }
        pendingPermissionResult = result
        val perms = mutableListOf(requiredAudioPermission())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            perms.add(Manifest.permission.POST_NOTIFICATIONS)
        }
        ActivityCompat.requestPermissions(this, perms.toTypedArray(), REQ_AUDIO_PERMISSION)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_AUDIO_PERMISSION) {
            pendingPermissionResult?.success(hasAudioPermission())
            pendingPermissionResult = null
        }
    }

    private fun isMp3OrWav(name: String?, mime: String?): Boolean {
        val lowerName = (name ?: "").lowercase()
        val lowerMime = (mime ?: "").lowercase()
        if (lowerName.endsWith(".mp3") || lowerName.endsWith(".wav")) return true
        return lowerMime == "audio/mpeg" ||
            lowerMime == "audio/mp3" ||
            lowerMime == "audio/wav" ||
            lowerMime == "audio/x-wav" ||
            lowerMime == "audio/wave" ||
            lowerMime == "audio/vnd.wave"
    }

    private fun formatLabel(name: String?, mime: String?): String {
        val lowerName = (name ?: "").lowercase()
        val lowerMime = (mime ?: "").lowercase()
        return if (lowerName.endsWith(".wav") || lowerMime.contains("wav")) "WAV" else "MP3"
    }

    private fun scanDeviceAudio(result: MethodChannel.Result) {
        if (!hasAudioPermission()) {
            result.success(emptyList<Map<String, Any?>>())
            return
        }
        ioExecutor.execute {
            val tracks = mutableListOf<Map<String, Any?>>()
            val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
            } else {
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            }
            val projection = mutableListOf(
                MediaStore.Audio.Media._ID,
                MediaStore.Audio.Media.TITLE,
                MediaStore.Audio.Media.ARTIST,
                MediaStore.Audio.Media.ALBUM,
                MediaStore.Audio.Media.ALBUM_ID,
                MediaStore.Audio.Media.DURATION,
                MediaStore.Audio.Media.SIZE,
                MediaStore.Audio.Media.DISPLAY_NAME,
                MediaStore.Audio.Media.MIME_TYPE,
                MediaStore.Audio.Media.DATE_ADDED
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                projection.add(MediaStore.Audio.Media.RELATIVE_PATH)
            } else {
                @Suppress("DEPRECATION")
                projection.add(MediaStore.Audio.Media.DATA)
            }

            val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 OR ${MediaStore.Audio.Media.DISPLAY_NAME} LIKE '%.mp3' OR ${MediaStore.Audio.Media.DISPLAY_NAME} LIKE '%.wav'"
            val sortOrder = "${MediaStore.Audio.Media.DATE_ADDED} DESC"

            try {
                contentResolver.query(
                    collection,
                    projection.toTypedArray(),
                    selection,
                    null,
                    sortOrder
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                    val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                    val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                    val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
                    val albumIdCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
                    val durCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
                    val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
                    val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
                    val mimeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.MIME_TYPE)
                    val addedCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)
                    val pathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        cursor.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
                    } else {
                        @Suppress("DEPRECATION")
                        cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
                    }

                    while (cursor.moveToNext()) {
                        val displayName = cursor.getString(nameCol) ?: ""
                        val mime = cursor.getString(mimeCol) ?: ""
                        if (!isMp3OrWav(displayName, mime)) continue

                        val id = cursor.getLong(idCol)
                        val contentUri = ContentUris.withAppendedId(collection, id)
                        val rawTitle = cursor.getString(titleCol)?.takeIf { it.isNotBlank() }
                            ?: displayName.substringBeforeLast('.')
                        val rawArtist = cursor.getString(artistCol)?.takeIf {
                            it.isNotBlank() && it != "<unknown>"
                        } ?: "Unknown Artist"
                        val rawAlbum = cursor.getString(albumCol)?.takeIf {
                            it.isNotBlank() && it != "<unknown>"
                        } ?: "Local Library"
                        val durationMs = cursor.getLong(durCol).coerceAtLeast(0L)
                        val sizeBytes = cursor.getLong(sizeCol).coerceAtLeast(0L)
                        val albumId = cursor.getLong(albumIdCol)
                        val dateAdded = cursor.getLong(addedCol)
                        val rawPath = if (pathCol >= 0) cursor.getString(pathCol) ?: "" else ""
                        val folder = rawPath
                            .trimEnd('/')
                            .substringAfterLast('/', rawPath.ifBlank { "Device Music" })
                            .ifBlank { "Device Music" }

                        tracks.add(
                            mapOf(
                                "id" to "ms_$id",
                                "title" to rawTitle,
                                "artist" to rawArtist,
                                "album" to rawAlbum,
                                "albumId" to albumId,
                                "durationMs" to durationMs,
                                "sizeBytes" to sizeBytes,
                                "format" to formatLabel(displayName, mime),
                                "uri" to contentUri.toString(),
                                "displayName" to displayName,
                                "folder" to folder,
                                "dateAdded" to dateAdded,
                                "isImported" to false
                            )
                        )
                    }
                }
            } catch (_: Exception) {
                // Return whatever we collected
            }
            mainHandler.post { result.success(tracks) }
        }
    }

    private fun launchFilePicker(result: MethodChannel.Result) {
        pendingPickerResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "audio/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("audio/mpeg", "audio/mp3", "audio/wav", "audio/x-wav", "audio/wave")
            )
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, REQ_PICK_FILES)
    }

    private fun launchFolderPicker(result: MethodChannel.Result) {
        pendingPickerResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, REQ_PICK_FOLDER)
    }

    @Deprecated("Handled for FlutterActivity SAF result compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_PICK_FILES && requestCode != REQ_PICK_FOLDER) return

        val callback = pendingPickerResult
        pendingPickerResult = null
        if (resultCode != RESULT_OK || data == null) {
            callback?.success(emptyList<Map<String, Any?>>())
            return
        }

        ioExecutor.execute {
            val found = mutableListOf<Map<String, Any?>>()
            if (requestCode == REQ_PICK_FILES) {
                val uris = mutableListOf<Uri>()
                val clip = data.clipData
                if (clip != null) {
                    for (i in 0 until clip.itemCount) {
                        uris.add(clip.getItemAt(i).uri)
                    }
                } else data.data?.let { uris.add(it) }

                for (uri in uris) {
                    try {
                        contentResolver.takePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                        )
                    } catch (_: Exception) {}
                    extractMetadataForUri(uri, "Added Files")?.let {
                        found.add(it)
                        saveImportedUri(uri.toString(), "Added Files")
                    }
                }
            } else {
                val treeUri = data.data
                if (treeUri != null) {
                    try {
                        contentResolver.takePersistableUriPermission(
                            treeUri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                        )
                    } catch (_: Exception) {}
                    val root = DocumentFile.fromTreeUri(this, treeUri)
                    if (root != null) {
                        collectAudioFromFolder(root, root.name ?: "Selected Folder", found, depth = 0)
                    }
                }
            }
            mainHandler.post { callback?.success(found) }
        }
    }

    private fun collectAudioFromFolder(
        dir: DocumentFile,
        folderName: String,
        out: MutableList<Map<String, Any?>>,
        depth: Int
    ) {
        if (depth > 4) return
        for (child in dir.listFiles()) {
            if (child.isDirectory) {
                collectAudioFromFolder(child, child.name ?: folderName, out, depth + 1)
            } else if (child.isFile && isMp3OrWav(child.name, child.type)) {
                extractMetadataForUri(child.uri, folderName)?.let {
                    out.add(it)
                    saveImportedUri(child.uri.toString(), folderName)
                }
            }
        }
    }

    private fun extractMetadataForUri(uri: Uri, folderName: String): Map<String, Any?>? {
        val doc = DocumentFile.fromSingleUri(this, uri)
        val displayName = doc?.name ?: uri.lastPathSegment?.substringAfterLast('/') ?: "Track"
        val mime = contentResolver.getType(uri) ?: doc?.type ?: ""
        if (!isMp3OrWav(displayName, mime)) return null

        var title = displayName.substringBeforeLast('.')
        var artist = "Unknown Artist"
        var album = folderName
        var durationMs = 0L

        val mmr = MediaMetadataRetriever()
        try {
            mmr.setDataSource(this, uri)
            mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                ?.takeIf { it.isNotBlank() }?.let { title = it }
            mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
                ?.takeIf { it.isNotBlank() }?.let { artist = it }
            mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM)
                ?.takeIf { it.isNotBlank() }?.let { album = it }
            mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()?.let { durationMs = it }
        } catch (_: Exception) {
        } finally {
            try { mmr.release() } catch (_: Exception) {}
        }

        val uriHash = uri.toString().hashCode().toUInt().toString(16)
        return mapOf(
            "id" to "saf_$uriHash",
            "title" to title,
            "artist" to artist,
            "album" to album,
            "albumId" to 0L,
            "durationMs" to durationMs,
            "sizeBytes" to (doc?.length() ?: 0L),
            "format" to formatLabel(displayName, mime),
            "uri" to uri.toString(),
            "displayName" to displayName,
            "folder" to folderName,
            "dateAdded" to (System.currentTimeMillis() / 1000L),
            "isImported" to true
        )
    }

    private fun saveImportedUri(uriString: String, folderName: String) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_IMPORTED, "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i)
            if (obj?.optString("uri") == uriString) return
        }
        arr.put(JSONObject().put("uri", uriString).put("folder", folderName))
        prefs.edit().putString(KEY_IMPORTED, arr.toString()).apply()
    }

    private fun loadImportedTracks(result: MethodChannel.Result) {
        ioExecutor.execute {
            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_IMPORTED, "[]") ?: "[]"
            val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
            val tracks = mutableListOf<Map<String, Any?>>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val uriStr = obj.optString("uri")
                val folder = obj.optString("folder", "Added Files")
                if (uriStr.isBlank()) continue
                extractMetadataForUri(Uri.parse(uriStr), folder)?.let { tracks.add(it) }
            }
            mainHandler.post { result.success(tracks) }
        }
    }

    private fun removeImportedTrack(call: MethodCall, result: MethodChannel.Result) {
        val uriStr = call.argument<String>("uri") ?: ""
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_IMPORTED, "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
        val updated = JSONArray()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            if (obj.optString("uri") != uriStr) updated.put(obj)
        }
        prefs.edit().putString(KEY_IMPORTED, updated.toString()).apply()
        result.success(true)
    }

    private fun loadAlbumArt(call: MethodCall, result: MethodChannel.Result) {
        val uriStr = call.argument<String>("uri") ?: ""
        val albumId = (call.argument<Number>("albumId") ?: 0L).toLong()
        if (uriStr.isBlank()) {
            result.success(null)
            return
        }
        ioExecutor.execute {
            var bytes: ByteArray? = null
            val mmr = MediaMetadataRetriever()
            try {
                mmr.setDataSource(this, Uri.parse(uriStr))
                val rawArt = mmr.embeddedPicture
                if (rawArt != null && rawArt.isNotEmpty()) {
                    bytes = downscaleImageBytes(rawArt, 320)
                }
            } catch (_: Exception) {
            } finally {
                try { mmr.release() } catch (_: Exception) {}
            }
            if (bytes == null && albumId > 0L && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                var bmp: android.graphics.Bitmap? = null
                try {
                    val albumUri = ContentUris.withAppendedId(
                        Uri.parse("content://media/external/audio/albumart"),
                        albumId
                    )
                    bmp = contentResolver.loadThumbnail(albumUri, Size(300, 300), null)
                    val out = ByteArrayOutputStream()
                    bmp.compress(android.graphics.Bitmap.CompressFormat.JPEG, 78, out)
                    bytes = out.toByteArray()
                } catch (_: Exception) {
                } finally {
                    bmp?.recycle()
                }
            }
            mainHandler.post { result.success(bytes) }
        }
    }

    private fun downscaleImageBytes(raw: ByteArray, maxDim: Int): ByteArray {
        val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
        android.graphics.BitmapFactory.decodeByteArray(raw, 0, raw.size, bounds)
        var sample = 1
        while (bounds.outWidth / sample > maxDim * 2 || bounds.outHeight / sample > maxDim * 2) {
            sample *= 2
        }
        val opts = android.graphics.BitmapFactory.Options().apply { inSampleSize = sample }
        val decoded = android.graphics.BitmapFactory.decodeByteArray(raw, 0, raw.size, opts)
            ?: return raw
        val out = ByteArrayOutputStream()
        decoded.compress(android.graphics.Bitmap.CompressFormat.JPEG, 78, out)
        decoded.recycle()
        return out.toByteArray()
    }

    private fun handleSetQueueAndPlay(call: MethodCall, result: MethodChannel.Result) {
        val queueRaw = call.argument<List<Map<String, Any?>>>("queue") ?: emptyList()
        val startIndex = (call.argument<Int>("startIndex") ?: 0).coerceIn(0, (queueRaw.size - 1).coerceAtLeast(0))
        val autoPlay = call.argument<Boolean>("autoPlay") ?: true
        val startPosMs = (call.argument<Number>("startPositionMs") ?: 0L).toLong()

        val items = queueRaw.map { t ->
            val id = t["id"]?.toString() ?: ""
            val title = t["title"]?.toString() ?: "Untitled"
            val artist = t["artist"]?.toString() ?: "Unknown Artist"
            val album = t["album"]?.toString() ?: "Local Library"
            val uri = t["uri"]?.toString() ?: ""
            MediaItem.Builder()
                .setMediaId(id)
                .setUri(Uri.parse(uri))
                .setMediaMetadata(
                    MediaMetadata.Builder()
                        .setTitle(title)
                        .setArtist(artist)
                        .setAlbumTitle(album)
                        .build()
                )
                .build()
        }
        currentQueueIds = queueRaw.map { it["id"]?.toString() ?: "" }

        withController { controller ->
            controller.setMediaItems(items, startIndex, startPosMs)
            controller.prepare()
            if (autoPlay) controller.play()
            emitPlayerState()
        }
        result.success(true)
    }

    private fun buildPlayerStateMap(): Map<String, Any?> {
        val c = mediaController
        val repeatMode = when (c?.repeatMode) {
            Player.REPEAT_MODE_ALL -> 1
            Player.REPEAT_MODE_ONE -> 2
            else -> 0
        }
        val currentIdx = c?.currentMediaItemIndex ?: -1
        val currentId = c?.currentMediaItem?.mediaId ?: ""
        return mapOf(
            "isPlaying" to (c?.isPlaying == true),
            "positionMs" to (c?.currentPosition?.coerceAtLeast(0L) ?: 0L),
            "durationMs" to (c?.duration?.takeIf { it > 0L } ?: 0L),
            "currentIndex" to currentIdx,
            "currentId" to currentId,
            "shuffle" to (c?.shuffleModeEnabled == true),
            "repeatMode" to repeatMode,
            "speed" to (c?.playbackParameters?.speed?.toDouble() ?: 1.0),
            "buffering" to (c?.playbackState == Player.STATE_BUFFERING),
            "completed" to (c?.playbackState == Player.STATE_ENDED)
        )
    }

    private fun emitPlayerState() {
        eventSink?.success(buildPlayerStateMap())
    }
}
