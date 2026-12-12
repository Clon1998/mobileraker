/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

package com.mobileraker.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File
import java.security.MessageDigest

/** Thumbnails of the printers' files, written by the app and read by the widgets */
object WidgetThumbnails {
    /** Widgets get their bitmaps through a binder, large ones are not rendered at all */
    private const val MAX_PIXEL_SIZE = 256

    private fun directory(context: Context, machineUUID: String) =
        File(File(context.filesDir, "home_widget_thumbnails"), machineUUID)

    /** Keyed by the file name without its folder, so a thumbnail of a previous print is never shown for a new one */
    private fun file(context: Context, machineUUID: String, fileName: String): File {
        val name = fileName.substringAfterLast('/')
        val hash = MessageDigest.getInstance("SHA-256").digest(name.toByteArray()).joinToString("") { "%02x".format(it) }
        return File(directory(context, machineUUID), "$hash.png")
    }

    fun has(context: Context, machineUUID: String, fileName: String) = file(context, machineUUID, fileName).exists()

    fun store(context: Context, machineUUID: String, fileName: String, bytes: ByteArray) {
        val source = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: throw IllegalArgumentException("Could not decode thumbnail")
        val scale = minOf(1f, MAX_PIXEL_SIZE.toFloat() / maxOf(source.width, source.height))
        val bitmap = if (scale < 1f) {
            Bitmap.createScaledBitmap(source, (source.width * scale).toInt(), (source.height * scale).toInt(), true)
        } else {
            source
        }

        val directory = directory(context, machineUUID)
        // Only keep the thumbnail of the current file
        directory.deleteRecursively()
        directory.mkdirs()
        file(context, machineUUID, fileName).outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    fun load(context: Context, printer: WidgetPrinter): Bitmap? {
        val fileName = printer.file ?: return null
        val file = file(context, printer.uuid, fileName)
        return if (file.exists()) BitmapFactory.decodeFile(file.path) else null
    }
}
