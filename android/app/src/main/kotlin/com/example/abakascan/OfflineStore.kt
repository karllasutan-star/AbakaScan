package com.example.abakascan

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONObject
import java.io.File
import java.util.UUID

class OfflineStore(private val context: Context) :
    SQLiteOpenHelper(context, "abakascan_local_v1.db", null, 2) {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("""CREATE TABLE records(id INTEGER PRIMARY KEY AUTOINCREMENT,
            owner TEXT NOT NULL, grade TEXT NOT NULL, confidence REAL NOT NULL,
            scores TEXT NOT NULL, model TEXT NOT NULL, created TEXT NOT NULL,
            image_file TEXT NOT NULL, thumbnail BLOB NOT NULL,
            sync_id TEXT NOT NULL, server_id TEXT, synced_at TEXT)""")
        db.execSQL("CREATE INDEX records_owner_id ON records(owner,id)")
        db.execSQL("CREATE UNIQUE INDEX records_sync_id ON records(sync_id)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            // SQLiteOpenHelper wraps this migration in a transaction. Keep all
            // existing account ownership, images, IDs, and result values.
            db.execSQL("ALTER TABLE records ADD COLUMN sync_id TEXT")
            db.execSQL("ALTER TABLE records ADD COLUMN server_id TEXT")
            db.execSQL("ALTER TABLE records ADD COLUMN synced_at TEXT")
            val ids = ArrayList<Long>()
            db.rawQuery("SELECT id FROM records", null).use { cursor ->
                while (cursor.moveToNext()) ids.add(cursor.getLong(0))
            }
            for (id in ids) {
                val values = ContentValues().apply { put("sync_id", UUID.randomUUID().toString()) }
                db.update("records", values, "id=?", arrayOf(id.toString()))
            }
            db.execSQL("CREATE UNIQUE INDEX records_sync_id ON records(sync_id)")
        }
    }

    private val columns = arrayOf(
        "id", "grade", "confidence", "scores", "model", "created", "sync_id", "server_id"
    )
    private fun imageDir() = File(context.noBackupFilesDir, "analysis_images").apply { mkdirs() }
    private fun now(): String = java.text.SimpleDateFormat(
        "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", java.util.Locale.US
    ).apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }.format(java.util.Date())

    private fun number(owner: String, id: Long): Int = readableDatabase.rawQuery(
        "SELECT COUNT(*) FROM records WHERE owner=? AND id<=?", arrayOf(owner, id.toString())
    ).use { cursor -> cursor.moveToFirst(); cursor.getInt(0) }

    private fun map(cursor: Cursor, number: Int): Map<String, Any> {
        val id = cursor.getLong(cursor.getColumnIndexOrThrow("id"))
        val scores = JSONObject(cursor.getString(cursor.getColumnIndexOrThrow("scores")))
        val serverColumn = cursor.getColumnIndexOrThrow("server_id")
        val result = mutableMapOf<String, Any>(
            "classification_id" to "local-$id",
            "analysis_number" to number,
            "predicted_grade" to cursor.getString(cursor.getColumnIndexOrThrow("grade")),
            "confidence" to cursor.getDouble(cursor.getColumnIndexOrThrow("confidence")),
            "grade_scores" to mapOf(
                "JK" to scores.getDouble("JK"),
                "S-I" to scores.getDouble("S-I"),
                "S-S2" to scores.getDouble("S-S2")
            ),
            "model_name" to cursor.getString(cursor.getColumnIndexOrThrow("model")),
            "created_at" to cursor.getString(cursor.getColumnIndexOrThrow("created")),
            "image_url" to "abakascan-local:local-$id",
            "saved_to_history" to true,
            "sync_id" to cursor.getString(cursor.getColumnIndexOrThrow("sync_id")),
            "synced" to !cursor.isNull(serverColumn)
        )
        if (!cursor.isNull(serverColumn)) result["server_classification_id"] = cursor.getString(serverColumn)
        return result
    }

    private fun id(value: String): Long = value.removePrefix("local-").toLongOrNull()?.takeIf { it > 0 }
        ?: throw IllegalArgumentException("Invalid saved analysis.")

    fun save(owner: String, result: Map<String, Any>, bytes: ByteArray, thumb: ByteArray): Map<String, Any> {
        val file = File(imageDir(), UUID.randomUUID().toString() + ".image")
        try {
            file.writeBytes(bytes)
            val values = ContentValues().apply {
                put("owner", owner)
                put("grade", result["predicted_grade"] as String)
                put("confidence", (result["confidence"] as Number).toDouble())
                put("scores", JSONObject(result["grade_scores"] as Map<*, *>).toString())
                put("model", result["model_name"] as String)
                put("created", now())
                put("image_file", file.name)
                put("thumbnail", thumb)
                put("sync_id", UUID.randomUUID().toString())
            }
            val rowId = writableDatabase.insertOrThrow("records", null, values)
            return get(owner, "local-$rowId")
        } catch (error: Exception) {
            file.delete()
            throw error
        }
    }

    fun history(owner: String): List<Map<String, Any>> = readableDatabase.query(
        "records", columns, "owner=?", arrayOf(owner), null, null, "id DESC"
    ).use { cursor ->
        val result = ArrayList<Map<String, Any>>()
        var number = cursor.count
        while (cursor.moveToNext()) result.add(map(cursor, number--))
        result
    }

    fun get(owner: String, value: String): Map<String, Any> {
        val rowId = id(value)
        return readableDatabase.query(
            "records", columns, "owner=? AND id=?", arrayOf(owner, rowId.toString()), null, null, null
        ).use { cursor ->
            require(cursor.moveToFirst()) { "Saved analysis not found for this account." }
            map(cursor, number(owner, rowId))
        }
    }

    fun pendingSync(owner: String): Map<String, Any> {
        val pendingCount = readableDatabase.rawQuery(
            "SELECT COUNT(*) FROM records WHERE owner=? AND server_id IS NULL", arrayOf(owner)
        ).use { cursor -> cursor.moveToFirst(); cursor.getInt(0) }
        val records = readableDatabase.query(
            "records", columns, "owner=? AND server_id IS NULL", arrayOf(owner), null, null, "id ASC", "10"
        ).use { cursor ->
            val result = ArrayList<Map<String, Any>>()
            while (cursor.moveToNext()) {
                val rowId = cursor.getLong(cursor.getColumnIndexOrThrow("id"))
                result.add(map(cursor, number(owner, rowId)))
            }
            result
        }
        return mapOf("pending_count" to pendingCount, "records" to records)
    }

    fun acknowledgeSync(owner: String, value: String, syncId: String, serverId: String): Boolean {
        require(serverId == "deleted" || (serverId.toLongOrNull() ?: 0L) > 0) { "Invalid server record ID." }
        val values = ContentValues().apply {
            put("server_id", serverId)
            put("synced_at", now())
        }
        return writableDatabase.update(
            "records", values, "owner=? AND id=? AND sync_id=? AND server_id IS NULL",
            arrayOf(owner, id(value).toString(), syncId)
        ) == 1
    }

    fun image(owner: String, value: String, full: Boolean): ByteArray = readableDatabase.query(
        "records", arrayOf("image_file", "thumbnail"), "owner=? AND id=?",
        arrayOf(owner, id(value).toString()), null, null, null
    ).use { cursor ->
        require(cursor.moveToFirst()) { "Saved image not found for this account." }
        if (full) File(imageDir(), cursor.getString(0)).readBytes() else cursor.getBlob(1)
    }

    fun delete(owner: String, value: String) {
        val rowId = id(value)
        val filename = readableDatabase.query(
            "records", arrayOf("image_file"), "owner=? AND id=?", arrayOf(owner, rowId.toString()), null, null, null
        ).use { cursor ->
            require(cursor.moveToFirst()) { "Saved analysis not found for this account." }
            cursor.getString(0)
        }
        check(writableDatabase.delete("records", "owner=? AND id=?", arrayOf(owner, rowId.toString())) == 1)
        File(imageDir(), filename).delete()
    }
}
