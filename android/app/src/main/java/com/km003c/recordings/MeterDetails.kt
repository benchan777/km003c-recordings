package com.km003c.recordings

import android.os.Build
import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.runtime.*
import androidx.compose.ui.graphics.graphicsLayer
import kotlinx.coroutines.CancellationException
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import java.text.NumberFormat
import java.util.Locale

private fun Number.formatted() = NumberFormat.getIntegerInstance().format(this)

// Use decimal units like the Mac. Round the combined byte count only once.
internal fun storageSize(bytes: Long, locale: Locale = Locale.getDefault()): String {
    if (bytes < 1000)
        return NumberFormat.getIntegerInstance(locale).format(bytes) +
            if (bytes == 1L) " byte" else " bytes"
    val kbHundredths = (bytes + 5) / 10
    val mb = kbHundredths >= 100000
    val hundredths = if (mb) (bytes + 5000) / 10000 else kbHundredths
    val format = NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 2 }
    return format.format(hundredths / 100.0) + if (mb) " MB" else " KB"
}

@Composable
internal fun BackPanel(back: () -> Unit, enabled: Boolean = true, content: @Composable () -> Unit) {
    var fraction by remember { mutableFloatStateOf(0f) }
    PredictiveBackHandler(enabled) { events ->
        try {
            events.collect { fraction = it.progress }
            back()
        } catch (_: CancellationException) {
            fraction = 0f
        }
    }
    Box(Modifier.fillMaxSize().graphicsLayer {
        scaleX = 1f - fraction * .07f
        scaleY = scaleX
        alpha = 1f - fraction * .25f
        shape = RoundedCornerShape((fraction * 28).dp)
        clip = fraction > 0f
    }) { content() }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DetailPage(
    title: String,
    back: () -> Unit,
    backLabel: String = "Back to recordings",
    items: LazyListScope.() -> Unit,
) {
    BackPanel(back) {
        Surface(
            Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background,
            contentColor = MaterialTheme.colorScheme.onSurface,
        ) {
            Column(Modifier.safeDrawingPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
                TopAppBar(
                    title = { Text(title, fontWeight = FontWeight.SemiBold) },
                    navigationIcon = { IconButton(onClick = back) { Icon(Icons.AutoMirrored.Filled.ArrowBack, backLabel) } },
                    modifier = Modifier.widthIn(max = 620.dp),
                    windowInsets = WindowInsets(0),
                )
                LazyColumn(
                    modifier = Modifier.widthIn(max = 620.dp).fillMaxWidth(),
                    contentPadding = PaddingValues(20.dp, 4.dp, 20.dp, 24.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                    content = items,
                )
            }
        }
    }
}

@Composable
private fun Details(title: String, vararg rows: Pair<String, String>) {
    Surface(shape = RoundedCornerShape(24.dp), color = MaterialTheme.colorScheme.surfaceContainerLow) {
        Column(
            Modifier.fillMaxWidth().padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(
                title,
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.primary,
            )
            rows.forEach { (label, value) ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(
                        label,
                        Modifier.weight(1f),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Text(
                        value,
                        Modifier.weight(1f),
                        fontWeight = FontWeight.Medium,
                        textAlign = androidx.compose.ui.text.style.TextAlign.End,
                    )
                }
            }
        }
    }
}

@Composable
private fun ReleaseHistory(back: () -> Unit) {
    DetailPage("What’s New", back, "Back to About") {
        items(androidReleases, key = { it.build }) { release ->
            val installed = release.build == BuildConfig.VERSION_CODE
            val colors = MaterialTheme.colorScheme
            Surface(
                shape = RoundedCornerShape(20.dp),
                color = if (installed) colors.primaryContainer else colors.surface,
                contentColor = colors.onSurface,
            ) {
                Column(
                    Modifier.fillMaxWidth().padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        "Version " +
                            release.version +
                            "  ·  Build " +
                            release.build +
                            if (installed) "  ·  Installed" else "",
                        style = MaterialTheme.typography.labelLarge,
                        color = colors.primary,
                        modifier = Modifier.semantics { heading() },
                    )
                    Text(
                        release.title,
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Text(release.summary, style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
    }
}

@Composable
internal fun About(connected: Boolean, granted: Boolean, serial: String?, back: () -> Unit) {
    val history = rememberSaveable { mutableStateOf(false) }
    if (history.value) {
        ReleaseHistory { history.value = false }
        return
    }
    DetailPage("About", back) {
        item {
            Details(
                "KM003C Recordings",
                "Version" to BuildConfig.VERSION_NAME,
                "Build" to BuildConfig.VERSION_CODE.toString(),
                "USB library" to "km003c-rs 0.4.0 (modified)",
            )
        }
        item {
            Surface(
                onClick = { history.value = true },
                shape = RoundedCornerShape(20.dp),
                color = MaterialTheme.colorScheme.primaryContainer,
                contentColor = MaterialTheme.colorScheme.onSurface,
            ) {
                Row(
                    Modifier.fillMaxWidth().padding(18.dp, 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            "What’s New",
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = FontWeight.SemiBold,
                        )
                        Text("Android release history", style = MaterialTheme.typography.bodyMedium)
                    }
                    Icon(
                        Icons.AutoMirrored.Filled.KeyboardArrowRight,
                        null,
                        tint = MaterialTheme.colorScheme.primary,
                    )
                }
            }
        }
        item {
            Details(
                "POWER-Z KM003C",
                "USB status" to
                    (if (granted) "Connected"
                    else if (connected) "Access required" else "Disconnected"),
                "Serial number" to (serial ?: "Unavailable"),
                "USB VID / PID" to "5FC9 / 0063",
            )
        }
        item {
            Details(
                "This phone",
                "Device" to Build.MODEL,
                "Android" to Build.VERSION.RELEASE,
                "API level" to Build.VERSION.SDK_INT.toString(),
            )
        }
        item {
            Text(
                "Raw graph reads samples directly. View graph previews the CSV. Both show positive magnitudes. CSV counts energy and charge in both directions and skips abrupt counter jumps. Raw JSON stays unchanged.",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
internal fun BrowseStorage(rows: List<Recording>, back: () -> Unit) {
    DetailPage("Browse storage", back) {
        item {
            Details(
                "Meter storage",
                "Recordings" to rows.size.formatted(),
                "Readings" to rows.sumOf { it.count.toLong() }.formatted(),
                "Sample data" to storageSize(rows.sumOf { it.bytes }),
            )
        }
        item {
            Text(
                "Sizes count 16 bytes per reading. The meter reports duration separately from the span between the first and last readings.",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        items(rows) { r ->
            Details(
                r.name,
                "Readings" to r.count.formatted(),
                "Sample limit" to (r.limit.takeIf { it > 0 }?.formatted() ?: "Unknown"),
                "Sample data" to storageSize(r.bytes),
                "Interval" to (if (r.ms > 0) seconds(r.ms) + " s" else "Unknown"),
                "Sample span" to
                    (if (r.ms > 0)
                        (((r.count - 1).coerceAtLeast(0).toLong() * r.ms / 1000).formatted() + " s")
                    else "Unknown"),
                "Meter duration" to (r.reported?.let { it.formatted() + " s" } ?: "Unknown"),
            )
        }
    }
}

@Composable
internal fun ConfirmChange(request: Change, resolve: (Boolean) -> Unit) {
    fun describe(r: Recording) = r.count.formatted() + " readings at " + seconds(r.ms) + " s"
    AlertDialog(
        onDismissRequest = { resolve(false) },
        title = { Text(request.original.name + " changed") },
        text = {
            Text(
                "The meter now lists " +
                    describe(request.updated) +
                    " instead of " +
                    describe(request.original) +
                    "."
            )
        },
        confirmButton = {
            TextButton(onClick = { resolve(true) }) {
                Text(if (request.view) "View updated recording" else "Export updated recording")
            }
        },
        dismissButton = { TextButton(onClick = { resolve(false) }) { Text("Cancel") } },
    )
}

@Composable
internal fun GraphDestination(close: () -> Unit, save: (Boolean) -> Unit) {
    AlertDialog(
        onDismissRequest = close,
        title = { Text("Save CSV") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("CSV adds Wh and Ah in both directions and skips abrupt counter jumps. Raw samples stay unchanged.")
                Button(onClick = { save(false) }, modifier = Modifier.fillMaxWidth()) {
                    Text("Save to Downloads")
                }
                OutlinedButton(onClick = { save(true) }, modifier = Modifier.fillMaxWidth()) {
                    Text("Choose location…")
                }
            }
        },
        confirmButton = { TextButton(onClick = close) { Text("Cancel") } },
    )
}
