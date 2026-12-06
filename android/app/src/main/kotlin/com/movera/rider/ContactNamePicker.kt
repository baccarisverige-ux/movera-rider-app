package com.movera.rider

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.ContactsContract
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * v0.18.205 guest booking R5 (owner 2026-12-06, Option 1): the phone's own contact picker. ACTION_PICK on
 * Contacts.CONTENT_URI gives the app a temporary read grant on the ONE contact the rider picks; no
 * READ_CONTACTS permission, no permission popup. Only DISPLAY_NAME is read (no phone, e-mail or photo);
 * nothing is stored or logged. The Dart side splits it at the first space.
 */
object ContactNamePicker {
    const val CHANNEL = "movera/contact_name_picker"
    private const val REQUEST = 0x6E41
    private var pending: MethodChannel.Result? = null

    fun register(engine: FlutterEngine, activity: Activity) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "pick") return@setMethodCallHandler result.notImplemented()
            // Fable G2: a pick whose result never came back must not block every later pick;
            // a new pick first answers the old one with null.
            pending?.success(null)
            pending = null
            try {
                pending = result
                activity.startActivityForResult(
                    Intent(Intent.ACTION_PICK, ContactsContract.Contacts.CONTENT_URI),
                    REQUEST,
                )
            } catch (_: ActivityNotFoundException) {
                pending = null
                result.success(null)
            } catch (_: SecurityException) {
                pending = null
                result.success(null)
            }
        }
    }

    /** Returns true when [requestCode] was ours. */
    fun onResult(activity: Activity, requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val result = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        var name: String? = null
        try {
            activity.contentResolver.query(
                uri,
                arrayOf(ContactsContract.Contacts.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor -> if (cursor.moveToFirst()) name = cursor.getString(0) }
        } catch (_: Exception) {
            name = null
        }
        result.success(name?.let { mapOf("displayName" to it) })
        return true
    }
}
