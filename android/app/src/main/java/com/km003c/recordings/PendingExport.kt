package com.km003c.recordings

import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.security.MessageDigest
import java.util.UUID

// Only a random identifier enters Android's saved state. The private cache is
// used solely while Choose location hands control to another application.
internal class PendingExport(cache: File) {
    private val dir = File(cache, "pending-exports")
    private fun file(id: String) = File(dir, UUID.fromString(id).toString())

    fun stage(doc: ExportDocument): String {
        val id = UUID.randomUUID().toString()
        dir.mkdirs()
        val target = file(id)
        try {
            DataOutputStream(target.outputStream().buffered()).use {
                it.writeUTF(doc.name)
                it.writeUTF(doc.mime)
                it.writeInt(doc.bytes.size)
                it.write(MessageDigest.getInstance("SHA-256").digest(doc.bytes))
                it.write(doc.bytes)
            }
            return id
        } catch (e: Exception) {
            target.delete()
            throw e
        }
    }

    fun recover(id: String): ExportDocument {
        val target = file(id)
        return DataInputStream(target.inputStream().buffered()).use {
            val name = it.readUTF()
            val mime = it.readUTF()
            val size = it.readInt()
            require(size > 0 && size.toLong() <= target.length())
            val digest = ByteArray(32)
            it.readFully(digest)
            val bytes = ByteArray(size)
            it.readFully(bytes)
            require(it.read() == -1 && MessageDigest.isEqual(digest, MessageDigest.getInstance("SHA-256").digest(bytes)))
            ExportDocument(name, mime, bytes)
        }
    }

    fun discard(id: String) { file(id).delete() }

    fun prune(active: String?) {
        val cutoff = System.currentTimeMillis() - 86_400_000L
        dir.listFiles()?.filter { it.name != active && it.lastModified() < cutoff }?.forEach { it.delete() }
    }
}
