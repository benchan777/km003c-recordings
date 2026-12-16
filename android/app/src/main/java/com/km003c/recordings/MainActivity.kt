package com.km003c.recordings

import android.content.*
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalView
import androidx.compose.animation.Crossfade
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.*

class MainActivity : ComponentActivity() {
    private val model by viewModels<MeterModel>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MeterTheme(dark = model.graph != null || isSystemInDarkTheme()) {
                val list = rememberLazyListState()
                val graph = model.graph
                val lightUi = !isSystemInDarkTheme() && graph == null
                SideEffect {
                    val bars =
                        androidx.core.view.WindowCompat.getInsetsController(
                            window,
                            window.decorView,
                        )
                    bars.isAppearanceLightStatusBars = lightUi
                    bars.isAppearanceLightNavigationBars = lightUi
                }
                val picker =
                    rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri
                        ->
                        if (uri != null) model.openGraph(uri)
                    }
                val openCsv: () -> Unit = { picker.launch(arrayOf("*/*")) }
                val create =
                    rememberLauncherForActivityResult(
                        ActivityResultContracts.StartActivityForResult()
                    ) { result ->
                        model.finishSave(
                            if (result.resultCode == RESULT_OK) result.data?.data else null
                        )
                    }
                val pending = model.pendingSave
                LaunchedEffect(pending) {
                    if (pending != null && !pending.pickerStarted) {
                        pending.pickerStarted = true
                        try {
                            create.launch(pending.intent())
                        } catch (e: Exception) {
                            model.finishSave(null)
                            model.problem =
                                "Could not open the file picker. Try saving to Downloads."
                        }
                    }
                }
                Crossfade(graph, label = "Recording viewer") { active ->
                    if (active != null)
                        key(active) {
                            var destination by
                                androidx.compose.runtime.saveable.rememberSaveable {
                                    mutableStateOf(false)
                                }
                            if (destination)
                                GraphDestination({ destination = false }) { custom ->
                                    destination = false
                                    model.saveGraph(custom)
                                }
                            GraphViewer(
                                active,
                                comparison = model.comparison.takeIf { model.preview?.data === active },
                                selectSeries = if (model.preview?.data === active) model::selectSeries else null,
                                save = if (model.preview != null) ({ destination = true }) else null,
                                saved = if (model.preview != null) model.last?.location else null,
                                saving = model.status != null || pending != null,
                                status = model.status,
                                error = model.problem,
                                openCsv = openCsv,
                                close = model::closeGraph,
                            )
                        }
                    else
                        Home(model, list, openCsv) { saved ->
                            try {
                                val send =
                                    Intent(Intent.ACTION_SEND).apply {
                                        type = saved.mime
                                        putExtra(Intent.EXTRA_STREAM, saved.uri)
                                        clipData =
                                            ClipData.newUri(contentResolver, saved.name, saved.uri)
                                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    }
                                startActivity(Intent.createChooser(send, "Share recording"))
                            } catch (e: Exception) {
                                model.problem = "Open the saved file in Files to share your export."
                            }
                        }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        model.sync()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        model.sync()
    }
}

private val Deep = Color(0xff103336)
private val Mint = Color(0xff76efd1)
private val Muted = Color(0xffbcd4d2)

internal fun seconds(ms: Int) =
    ms.toBigDecimal().movePointLeft(3).stripTrailingZeros().toPlainString()

internal fun Recording.intervalText() =
    if (ms > 0) "${seconds(ms)} s interval" else "Unknown interval"

private fun duration(r: Recording): String {
    if (r.ms <= 0) return "Unknown duration"
    val s = (r.count - 1).coerceAtLeast(0).toLong() * r.ms / 1000
    return graphDuration(s)
}

@Composable
private fun MeterGraphic() {
    Canvas(Modifier.width(99.dp).height(77.dp)) {
        val k = size.width / 122
        fun pt(x: Int, y: Int) = Offset(x * k, y * k)
        fun rect(x: Int, y: Int, w: Int, h: Int, r: Int, tint: Color) {
            drawRoundRect(tint, pt(x, y), Size(w * k, h * k), CornerRadius(r * k))
        }
        rect(2, 37, 26, 20, 4, Color(0xffb6cac9))
        rect(7, 41, 11, 12, 2, Color(0xff809f9e))
        rect(20, 15, 100, 66, 10, Color(0xff759999))
        rect(21, 16, 98, 64, 10, Color(0xff263f46))
        rect(26, 21, 88, 53, 6, Color(0xff071d22))
        rect(88, 10, 17, 5, 2, Color(0xfff7bd65))
        rect(60, 10, 14, 5, 2, Muted)
        for (y in 31..67 step 9) drawLine(Deep, pt(31, y), pt(109, y), k)
        for (x in 34..109 step 9) drawLine(Deep, pt(x, 27), pt(x, 70), k)
        val path =
            Path().apply {
                moveTo(31 * k, 54 * k)
                listOf(
                        44 to 54,
                        50 to 46,
                        56 to 52,
                        64 to 32,
                        73 to 62,
                        81 to 44,
                        87 to 51,
                        108 to 51,
                    )
                    .forEach { (x, y) -> lineTo(x * k, y * k) }
            }
        drawPath(
            path,
            Mint,
            style = Stroke(2.4f * k, cap = StrokeCap.Round, join = StrokeJoin.Round),
        )
        drawCircle(Color(0xfff7bd65), 2.7f * k, pt(107, 51))
    }
}

@Composable
internal fun MeterTheme(dark: Boolean = isSystemInDarkTheme(), dynamic: Boolean = true, content: @Composable () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val palette = when {
        dynamic && android.os.Build.VERSION.SDK_INT >= 31 ->
            if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        dark -> darkColorScheme(
            primary = Mint, onPrimary = Deep, primaryContainer = Color(0xff19423f),
            onPrimaryContainer = Color(0xffd5fff2), background = Color(0xff101817),
            surface = Color(0xff101817), surfaceContainer = Color(0xff202c29),
            surfaceContainerLow = Color(0xff1c2624), surfaceContainerHigh = Color(0xff283330),
            onSurface = Color(0xffe6f1ee), onSurfaceVariant = Color(0xffbecdc8),
            secondaryContainer = Color(0xff314d45), onSecondaryContainer = Color(0xffccf8e9),
        )
        else -> lightColorScheme(
            primary = Color(0xff00665a), onPrimary = Color.White,
            primaryContainer = Color(0xffd4f5e5), onPrimaryContainer = Color(0xff073930),
            background = Color(0xfff5f9f6), surface = Color(0xfff5f9f6),
            surfaceContainerLow = Color.White, surfaceContainer = Color(0xffebf2ed),
            surfaceContainerHigh = Color(0xffe5eee8), onSurface = Color(0xff14221e),
            onSurfaceVariant = Color(0xff46554f), secondaryContainer = Color(0xffbcf4d9),
            onSecondaryContainer = Color(0xff063b2e),
        )
    }
    MaterialTheme(colorScheme = palette, content = content)
}

private fun countText(r: Recording) = java.text.NumberFormat.getIntegerInstance().format(r.count) +
    if (r.count == 1) " reading" else " readings"

@Composable
private fun Home(vm: MeterModel, list: LazyListState, openCsv: () -> Unit, share: (Saved) -> Unit) {
    val busy = vm.status != null || vm.pendingSave != null
    val view = LocalView.current
    DisposableEffect(busy) {
        view.keepScreenOn = busy
        onDispose { view.keepScreenOn = false }
    }
    var page by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf("") }
    val rows = vm.entries
    if (page == "about") {
        About(vm.meter != null, vm.granted, vm.serial) { page = "" }
        return
    }
    if (page == "storage" && rows != null) {
        BrowseStorage(rows) { page = "" }
        return
    }
    LaunchedEffect(rows) { if (rows == null && page == "storage") page = "" }
    vm.change?.let { ConfirmChange(it, vm::resolveChange) }
    vm.transfer?.let { TransferDialog(it) }
    var choice by remember(vm.meter, rows) { mutableStateOf<Recording?>(null) }
    val messages = remember { SnackbarHostState() }
    val saved = vm.last
    var announced by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(saved, vm.problem) {
        val issue = vm.problem
        if (issue != null) {
            if (messages.showSnackbar(issue, if (vm.granted) "Refresh" else "Dismiss",
                    withDismissAction = true, duration = SnackbarDuration.Long) == SnackbarResult.ActionPerformed) {
                if (vm.granted) vm.sync(true) else vm.problem = null
            }
        } else if (saved != null && announced != saved.uri.toString()) {
            announced = saved.uri.toString()
            if (messages.showSnackbar(saved.location, "Share", duration = SnackbarDuration.Long) ==
                SnackbarResult.ActionPerformed) share(saved)
        }
    }
    RecordingsScreen(list, messages, vm.meter != null, vm.granted, vm.serial, rows, busy,
        if (vm.transfer == null) vm.status else null, saved, vm.problem,
        refresh = { vm.sync(true) }, about = { page = "about" }, storage = { page = "storage" },
        openCsv = openCsv, share = share, openSaved = { vm.openGraph(it.uri, it.name) },
        dismiss = { vm.problem = null }, choose = { choice = it })
    choice?.let { r ->
        RecordingActions(r, { choice = null }, { choice = null; vm.viewRecording(r) },
            { choice = null; vm.viewRawRecording(r) }) { raw, custom ->
                choice = null
                vm.export(r, raw, custom)
            }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RecordingsScreen(
    list: LazyListState, messages: SnackbarHostState, connected: Boolean, ready: Boolean,
    serial: String?, rows: List<Recording>?, busy: Boolean, status: String?, saved: Saved?, issue: String?,
    refresh: () -> Unit, about: () -> Unit, storage: () -> Unit, openCsv: () -> Unit,
    share: (Saved) -> Unit, openSaved: (Saved) -> Unit, dismiss: () -> Unit, choose: (Recording) -> Unit,
) {
    val colors = MaterialTheme.colorScheme
    var menu by remember { mutableStateOf(false) }
    Scaffold(
        contentWindowInsets = WindowInsets.safeDrawing,
        topBar = {
            TopAppBar(
                title = { Text("Recordings", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold) },
                actions = {
                    IconButton(onClick = refresh, enabled = !busy) { Icon(Icons.Default.Refresh, "Refresh") }
                    Box {
                        IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, "More options") }
                        DropdownMenu(menu, onDismissRequest = { menu = false }) {
                            if (saved != null) {
                                if (saved.mime == "text/csv")
                                    DropdownMenuItem(text = { Text("View last CSV") }, enabled = !busy,
                                        onClick = { menu = false; openSaved(saved) })
                                DropdownMenuItem(text = { Text("Share last export") },
                                    leadingIcon = { Icon(Icons.Default.Share, null) },
                                    onClick = { menu = false; share(saved) })
                                HorizontalDivider()
                            }
                            DropdownMenuItem(text = { Text("About") }, enabled = !busy,
                                leadingIcon = { Icon(Icons.Default.Info, null) }, onClick = { menu = false; about() })
                        }
                    }
                }
            )
        },
        snackbarHost = { SnackbarHost(messages) },
        floatingActionButton = {
            if (!busy) ExtendedFloatingActionButton(
                text = { Text("Open CSV", fontWeight = FontWeight.SemiBold) },
                icon = { Icon(androidx.compose.ui.res.painterResource(R.drawable.folder), "Open CSV") },
                onClick = openCsv, containerColor = colors.secondaryContainer,
                contentColor = colors.onSecondaryContainer, shape = CircleShape,
            )
        },
    ) { padding ->
        Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.TopCenter) {
            LazyColumn(
                state = list, modifier = Modifier.widthIn(max = 620.dp).fillMaxSize(),
                contentPadding = PaddingValues(16.dp, 12.dp, 16.dp, 108.dp),
                verticalArrangement = Arrangement.spacedBy(5.dp),
            ) {
                item {
                    Surface(shape = RoundedCornerShape(26.dp), color = colors.primaryContainer,
                        contentColor = colors.onPrimaryContainer) {
                        Column(Modifier.fillMaxWidth().padding(18.dp, 14.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(Modifier.size(9.dp).background(if (ready) Color(0xff16a668) else colors.onPrimaryContainer, CircleShape))
                                        Spacer(Modifier.width(8.dp))
                                        Text(if (ready) "Connected" else if (connected) "USB detected" else "Disconnected",
                                            style = MaterialTheme.typography.labelLarge)
                                    }
                                    Text("KM003C", fontSize = 26.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 6.dp))
                                    Text(if (ready) serial?.let { "Serial $it" } ?: "Serial unavailable" else "USB-C meter",
                                        style = MaterialTheme.typography.bodyMedium)
                                }
                                MeterGraphic()
                            }
                            if (ready && rows != null) {
                                Spacer(Modifier.height(12.dp))
                                HorizontalDivider(color = colors.onPrimaryContainer.copy(alpha = .16f))
                                Row(Modifier.fillMaxWidth().clickable(enabled = !busy, onClick = storage).heightIn(min = 48.dp),
                                    verticalAlignment = Alignment.CenterVertically) {
                                    Icon(androidx.compose.ui.res.painterResource(R.drawable.storage), null, Modifier.size(20.dp))
                                    Spacer(Modifier.width(10.dp))
                                    val count = if (rows.size == 1) "1 recording" else "${rows.size} recordings"
                                    Text("$count · ${storageSize(rows.sumOf { it.bytes })}",
                                        Modifier.weight(1f).padding(end = 8.dp))
                                    Text("Storage", fontWeight = FontWeight.Medium)
                                    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null)
                                }
                            } else if (!ready) {
                                Text(if (connected) "Allow USB access to read the recordings saved on your meter."
                                    else "Connect your phone to the meter’s HID/PC port with a USB-C data cable.",
                                    Modifier.padding(vertical = 14.dp))
                                Button(onClick = refresh, enabled = !busy, modifier = Modifier.fillMaxWidth()) {
                                    Text(if (connected) "Allow USB access" else "Check connection")
                                }
                            }
                        }
                    }
                }
                status?.let { item {
                    Text(it, Modifier.padding(vertical = 10.dp), fontWeight = FontWeight.Medium)
                    LinearProgressIndicator(Modifier.fillMaxWidth())
                } }
                if (issue != null && messages.currentSnackbarData == null) item {
                    Surface(shape = RoundedCornerShape(18.dp), color = colors.errorContainer) {
                        Column(Modifier.fillMaxWidth().padding(16.dp)) {
                            Text(issue)
                            TextButton(onClick = dismiss) { Text("Dismiss", color = colors.onErrorContainer) }
                        }
                    }
                }
                if (ready && rows != null) {
                    item { Text("Saved on meter", Modifier.padding(4.dp, 16.dp, 4.dp, 10.dp),
                        style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold) }
                    if (rows.isEmpty()) item { Text("No saved recordings. Finish a recording on the meter, then tap Refresh.") }
                    itemsIndexed(rows) { i, r ->
                        val top = if (i == 0) 20.dp else 8.dp
                        val bottom = if (i == rows.lastIndex) 20.dp else 8.dp
                        Surface(onClick = { choose(r) }, enabled = !busy && r.count > 0,
                            shape = RoundedCornerShape(top, top, bottom, bottom), color = colors.surfaceContainerLow) {
                            Row(Modifier.fillMaxWidth().padding(14.dp, 12.dp), verticalAlignment = Alignment.CenterVertically) {
                                Box(Modifier.size(40.dp).background(colors.secondaryContainer, CircleShape), contentAlignment = Alignment.Center) {
                                    TraceIcon(colors.onSecondaryContainer)
                                }
                                Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(r.name, Modifier.weight(1f).padding(end = 8.dp),
                                            style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                                        Text(r.intervalText(), style = MaterialTheme.typography.labelMedium,
                                            color = colors.onSurfaceVariant)
                                    }
                                    Text(duration(r) + " · " + countText(r), style = MaterialTheme.typography.bodyMedium, color = colors.onSurfaceVariant)
                                }
                                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = colors.onSurfaceVariant)
                            }
                        }
                    }
                } else if (!ready) item {
                    Text("Before connecting", Modifier.padding(vertical = 12.dp), style = MaterialTheme.typography.titleMedium)
                    Text("Finish the recording on the meter first. Then view its graph directly or export CSV or raw JSON.", color = colors.onSurfaceVariant)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RecordingActions(r: Recording, close: () -> Unit, view: () -> Unit, rawView: () -> Unit,
    save: (Boolean, Boolean) -> Unit) {
    var format by androidx.compose.runtime.saveable.rememberSaveable(r.name) { mutableStateOf<Boolean?>(null) }
    val colors = MaterialTheme.colorScheme
    val valid = r.ms > 0 && r.count > 0
    ModalBottomSheet(
        onDismissRequest = close,
        sheetState = rememberBottomSheetState(
            initialValue = SheetValue.Hidden,
            enabledValues = setOf(SheetValue.Hidden, SheetValue.Expanded),
        ),
    ) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(22.dp, 0.dp, 22.dp, 24.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(r.name, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
            Text(duration(r) + " · " + countText(r) + " · " + r.intervalText(),
                color = colors.onSurfaceVariant)
            val raw = format
            if (raw == null) {
                if (!valid) Text("The meter did not save a valid interval. Raw JSON is available.", color = colors.error)
                Button(view, Modifier.fillMaxWidth().heightIn(min = 50.dp), enabled = valid) {
                    TraceIcon(colors.onPrimary); Spacer(Modifier.width(12.dp)); Text("View graph")
                }
                OutlinedButton(rawView, Modifier.fillMaxWidth().heightIn(min = 50.dp), enabled = valid) {
                    TraceIcon(colors.primary); Spacer(Modifier.width(12.dp)); Text("View raw graph")
                }
                Text("Export", Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleMedium)
                Surface(shape = RoundedCornerShape(20.dp), color = colors.surfaceContainerLow) {
                    Column {
                        for (isRaw in listOf(false, true)) {
                            if (isRaw) HorizontalDivider()
                            val enabled = if (isRaw) r.count > 0 else valid
                            Row(Modifier.fillMaxWidth().clickable(enabled = enabled) { format = isRaw }.padding(16.dp),
                                verticalAlignment = Alignment.CenterVertically) {
                                Icon(androidx.compose.ui.res.painterResource(R.drawable.document), null)
                                Text(if (isRaw) "Save raw JSON" else "Save CSV", Modifier.weight(1f).padding(horizontal = 14.dp),
                                    fontWeight = FontWeight.Medium, color = if (enabled) colors.onSurface else colors.outline)
                                Icon(androidx.compose.ui.res.painterResource(R.drawable.download), null, tint = colors.primary)
                            }
                        }
                    }
                }
            } else {
                Text(if (raw) "Raw JSON keeps signed readings and the original meter summary."
                    else "CSV counts Wh and Ah in both directions and skips abrupt counter jumps.",
                    color = colors.onSurfaceVariant, modifier = Modifier.padding(vertical = 10.dp))
                Button({ save(raw, false) }, Modifier.fillMaxWidth().heightIn(min = 50.dp)) { Text("Save to Downloads") }
                OutlinedButton({ save(raw, true) }, Modifier.fillMaxWidth().heightIn(min = 50.dp)) { Text("Choose location…") }
                TextButton({ format = null }) { Text("Back to actions") }
            }
        }
    }
}

@Composable
internal fun TransferDialog(transfer: MeterTransfer) {
    var now by remember(transfer) { mutableLongStateOf(transfer.started) }
    LaunchedEffect(transfer) {
        while (true) {
            now = System.nanoTime() / 1_000_000
            kotlinx.coroutines.delay(125)
        }
    }
    // Observe the timer in this scope as well as in the dialog so the
    // IO thread's latest snapshot is read before the slots recompose.
    val tick = now
    val current = transfer.state
    val stopping = transfer.cancelled
    val colors = MaterialTheme.colorScheme
    AlertDialog(
        onDismissRequest = {},
        icon = { Icon(androidx.compose.ui.res.painterResource(R.drawable.download), null) },
        title = { Text(transfer.title, fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(transfer.name, color = colors.onSurfaceVariant)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        if (stopping) "Cancelling…" else current.phase,
                        Modifier.weight(1f),
                        fontWeight = FontWeight.SemiBold,
                    )
                    if (current.total > 0)
                        Text(
                            (100 * current.done / current.total).toString() + "%",
                            color = colors.primary,
                            fontWeight = FontWeight.Bold,
                        )
                }
                if (current.total > 0) {
                    val fraction by androidx.compose.animation.core.animateFloatAsState(
                        current.done.toFloat() / current.total, label = "Transfer progress")
                    LinearProgressIndicator(
                        progress = { fraction },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Text(
                        current.done.toString() +
                            " of " +
                            current.total +
                            " readings  ·  " +
                            (current.total - current.done) +
                            " left"
                    )
                } else LinearProgressIndicator(Modifier.fillMaxWidth())
                val timing = current.timing(tick)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (current.total > 0)
                        CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
                    Text(
                        elapsed(tick - transfer.started, false) +
                            " elapsed" +
                            (timing?.let { "  ·  " + it } ?: ""),
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = !stopping && !transfer.committing,
                onClick = { transfer.cancel() },
            ) {
                Text("Cancel")
            }
        },
    )
}
