package com.km003c.recordings

import androidx.compose.material3.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import java.io.File
import java.util.Locale
import kotlin.math.*
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.*

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34, 37], qualifiers = "w412dp-h892dp-xxhdpi")
class ViewerTest {
    @Test fun navigatorReuse() {
        val d = GraphData("Long",List(10000) { i ->
            Reading(i*1000L, emptyList(), DoubleArray(6) { i%23 + it.toDouble() })
        })
        val paths = NavigatorPaths(d, d.allBands)
        val size = androidx.compose.ui.geometry.Size(1100f, 140f)
        val first = paths.lines(ALL_TRACES,size,3f)
        val elapsed = kotlin.system.measureNanoTime {
            repeat(240) { i ->
                val window = d.section(i/480.0, .5+i/480.0)
                d.bands(d.visible(window), DEFAULT_TRACES)
                val lines = paths.lines(if (i%2==0) DEFAULT_TRACES else ALL_TRACES,size,3f)
                lines.forEachIndexed { j, line -> Assert.assertSame(first[j],line) }
            }
        }
        println("Navigator benchmark: 10000 samples, 240 pans, zero rebuilds, ${elapsed/1e6} ms")
        Assert.assertNotSame(first.first(),paths.lines(ALL_TRACES,size*2f,3f).first())
    }

    @Test fun scaleModes() {
        val d = sampleData()
        rule.setContent { MaterialTheme { GraphViewer(d) {} } }
        for (option in listOf("Smooth lines","Precision","Zero-based","Auto")) {
            rule.onNodeWithContentDescription("Y-axis menu").performClick()
            rule.onNodeWithText(option).performClick()
        }
        rule.onNodeWithText("3 off scale").assertIsDisplayed()
        save("Smooth")
    }
    @get:Rule val rule = createAndroidComposeRule<androidx.activity.ComponentActivity>()

    @Test
    fun storage() {
        val rows =
            catalog(
                """[{"name":"A04.d","count":4376,"ms":1000,"limit":10000,"key":"abc","reported":4400}]"""
                    .toByteArray()
            )
        rule.setContent { MaterialTheme { BrowseStorage(rows) {} } }
        rule.onNodeWithText("10,000").assertIsDisplayed()
        rule.onNodeWithText("4,400 s").assertIsDisplayed()
        rule.onNodeWithText("4,375 s").assertIsDisplayed()
        rule.onAllNodesWithText("70.02 KB").assertCountEquals(2)
        save("Storage")
    }

    @Test
    fun aboutPage() {
        rule.setContent { MaterialTheme { About(true, true, "000123") {} } }
        rule.onNodeWithText(BuildConfig.VERSION_NAME).assertIsDisplayed()
        rule.onNodeWithText("000123").assertIsDisplayed()
        save("About")
    }

    @Test
    fun releaseHistory() {
        var closed = false
        rule.setContent { MaterialTheme { About(false, false, null) { closed = true } } }
        rule.onNodeWithText("What’s New").assertIsDisplayed().performClick()
        rule
            .onNodeWithText(
                "Version " +
                    BuildConfig.VERSION_NAME +
                    "  ·  Build " +
                    BuildConfig.VERSION_CODE +
                    "  ·  Installed"
            )
            .assertIsDisplayed()
        rule.onNodeWithText(androidReleases.first().title).assertIsDisplayed()
        save("WhatsNew")
        rule.onNode(hasScrollToIndexAction()).performScrollToIndex(androidReleases.indexOfFirst { it.version == "2.1.0" })
        rule.onNodeWithText("Android 17 support").assertIsDisplayed()
        rule.onNode(hasScrollToIndexAction()).performScrollToIndex(androidReleases.lastIndex)
        rule.onNodeWithText("First Android release").assertIsDisplayed()
        rule.onNodeWithContentDescription("Back to About").performClick()
        rule.onNodeWithText("About").assertIsDisplayed()
        Assert.assertFalse(closed)
        rule.onNodeWithContentDescription("Back to recordings").performClick()
        Assert.assertTrue(closed)
    }

    @Test
    fun signedCsvOpensAtLargestMagnitude() {
        val header = "Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)"
        val csv = header + "\n12,1,12,12,0,0,0\n12,-2,-24,-6,-0.006667,-0.000556,1000"
        val d = readGraph(csv.reader(), "signed.csv")
        rule.setContent { MaterialTheme { GraphViewer(d) {} } }
        rule.onNodeWithText("Sample 2 of 2").assertExists()
        rule.onNodeWithText("24 W").assertExists()
        rule.onNodeWithText("2 A").assertExists()
        rule.onNodeWithText("0.006667 Wh").assertExists()
        save("Magnitude")
    }

    @Test
    fun rawPowerFitsTileWithoutChangingSamples() {
        val bytes = java.nio.ByteBuffer.allocate(32).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        repeat(2) { bytes.putInt(4671824).putInt(2853892).putInt(0).putInt(0) }
        val graph = Samples(bytes.array(), 2).rawGraph("A11.d", 1000) {}
        rule.setContent { MaterialTheme { GraphViewer(graph) {} } }
        rule.onNodeWithText("13.3329 W").assertIsDisplayed()
        Assert.assertEquals("13.332881139008", graph.rows.first().raw[2])
        save("RawPower")
    }

    @Test
    fun openAndSave() {
        var opened = false
        var custom: Boolean? = null
        val d = sampleData()
        val show = androidx.compose.runtime.mutableStateOf(false)
        rule.setContent {
            MaterialTheme {
                GraphViewer(d, save = { show.value = true }, openCsv = { opened = true }) {}
                if (show.value)
                    GraphDestination({ show.value = false }) {
                        custom = it
                        show.value = false
                    }
            }
        }
        rule.onNodeWithText("Open CSV").assertIsDisplayed().performClick()
        Assert.assertTrue(opened)
        save("MeterGraph")
        rule.onNodeWithText("Save CSV").performClick()
        rule.onNodeWithText("Choose location…").performClick()
        Assert.assertEquals(true, custom)
        rule.onNodeWithText("Save CSV").performClick()
        rule.onNodeWithText("Save to Downloads").performClick()
        Assert.assertEquals(false, custom)
    }

    @Test
    fun rawLocation() {
        var request: Pair<Boolean, Boolean>? = null
        rule.setContent {
            MaterialTheme {
                RecordingActions(Recording("A04.d", 4376, 1000, "a"), {}, {}, {}) { raw, custom ->
                    request = raw to custom
                }
            }
        }
        rule.onNodeWithText("Save raw JSON").performClick()
        rule.onNodeWithText("Choose location…").performClick()
        Assert.assertEquals(true to true, request)
    }

    @Test
    fun changedList() {
        val r = Recording("A01.d", 12, 1000, "old")
        var accepted: Boolean? = null
        rule.setContent {
            MaterialTheme {
                ConfirmChange(Change(r, r.copy(count = 13), false, true, false)) { accepted = it }
            }
        }
        rule.onNodeWithText("Cancel").performClick()
        Assert.assertEquals(false, accepted)
        rule.onNodeWithText("View updated recording").performClick()
        Assert.assertEquals(true, accepted)
    }

    @Test
    fun exportDocumentRoundTrip() {
        val input = File("src/test/resources/mac.csv").readBytes()
        val file = ExportDocument("A04.csv", "text/csv", input)
        val intent = file.intent()
        Assert.assertEquals(android.content.Intent.ACTION_CREATE_DOCUMENT, intent.action)
        Assert.assertEquals("A04.csv", intent.getStringExtra(android.content.Intent.EXTRA_TITLE))
        Assert.assertEquals("text/csv", intent.type)
        val out = File(rule.activity.cacheDir, "chosen.csv")
        val uri = android.net.Uri.fromFile(out)
        file.write(rule.activity.contentResolver, uri)
        Assert.assertArrayEquals(input, out.readBytes())
        val vm = androidx.lifecycle.ViewModelProvider(rule.activity)[MeterModel::class.java]
        fun awaitRead() {
            rule.waitUntil(5000) {
                org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
                vm.status == null
            }
        }
        vm.openGraph(uri, "chosen.csv")
        awaitRead()
        Assert.assertEquals("chosen.csv", vm.graph?.name)
        val first = vm.graph
        vm.openGraph(android.net.Uri.fromFile(File(rule.activity.cacheDir, "missing.csv")))
        awaitRead()
        Assert.assertSame(first, vm.graph)
        Assert.assertNotNull(vm.problem)
        vm.openGraph(uri, "second.csv")
        awaitRead()
        Assert.assertEquals("second.csv", vm.graph?.name)
        Assert.assertNull(vm.problem)
    }

    @Test fun restoreAfterPickerProcessLoss() {
        val app = rule.activity.application
        val doc = ExportDocument("A.csv", "text/csv", File("src/test/resources/mac.csv").readBytes())
        val cache = PendingExport(app.cacheDir)
        val id = cache.stage(doc)
        val state = androidx.lifecycle.SavedStateHandle(mapOf("pendingExport" to id))
        val vm = MeterModel(app, state)
        val target = File(app.cacheDir, "recovered.csv")
        vm.finishSave(android.net.Uri.fromFile(target))
        rule.waitUntil(5000) {
            org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
            vm.status == null
        }
        Assert.assertNull(vm.problem)
        Assert.assertArrayEquals(doc.bytes, target.readBytes())
        Assert.assertNull(state.get<String>("pendingExport"))
        Assert.assertFalse(File(app.cacheDir, "pending-exports/$id").exists())
    }

    @Test fun lightRecordings() = checkRecordings(false)
    @Test fun darkRecordings() = checkRecordings(true)

    private fun checkRecordings(dark: Boolean) {
        val rows = listOf(1614,4132,1126,4376,545,7681,6).mapIndexed { i, n ->
            Recording("A0" + (7-i) + ".d", n, if (i == 0) 500 else 1000, i.toString())
        }.reversed().byRecordingNumber()
        var picked = ""
        val saved = Saved("test.csv", android.net.Uri.parse("content://example/test.csv"), "text/csv")
        rule.setContent {
            MeterTheme(dark, dynamic = false) {
                RecordingsScreen(androidx.compose.foundation.lazy.rememberLazyListState(),
                    androidx.compose.runtime.remember { SnackbarHostState() },
                    true, true, "000123", rows, false, null, saved, null,
                    {}, { picked = "about" }, { picked = "storage" }, { picked = "csv" },
                    { picked = "share" }, { picked = "saved" }, {}, { picked = it.name })
            }
        }
        rule.onNodeWithText("7 recordings · ${storageSize(311680L)}").assertIsDisplayed()
        rule.onNodeWithText("0.5 s interval").assertIsDisplayed()
        rule.onNodeWithText("Storage").performClick()
        Assert.assertEquals("storage", picked)
        rule.onNodeWithText("A07.d").performClick()
        Assert.assertEquals("A07.d", picked)
        val open = rule.onNodeWithContentDescription("Open CSV").assertIsDisplayed()
        Assert.assertTrue(open.getUnclippedBoundsInRoot().bottom <=
            rule.onNodeWithText("A07.d").getUnclippedBoundsInRoot().top)
        open.performClick()
        Assert.assertEquals("csv", picked)
        save(if (dark) "DarkHome" else "LightHome")
        rule.onNodeWithContentDescription("More options").performClick()
        rule.onNodeWithText("Share last export").performClick()
        Assert.assertEquals("share", picked)
        rule.onNodeWithContentDescription("More options").performClick()
        rule.onNodeWithText("About").performClick()
        Assert.assertEquals("about", picked)
    }

    @Test fun missingInterval() {
        rule.setContent {
            MeterTheme {
                RecordingActions(Recording("A01.d", 23, 0, "a"), {}, {}, {}) { _, _ -> }
            }
        }
        rule.onNodeWithText("View graph").assertIsNotEnabled()
        rule.onNodeWithText("View raw graph").assertIsNotEnabled()
        rule.onNodeWithText("Save CSV").assertIsNotEnabled()
        rule.onNodeWithText("Save raw JSON").assertIsEnabled()
    }

    private fun save(tag: String) {
        rule.waitForIdle()
        val bitmap =
            rule.runOnIdle {
                val v = rule.activity.window.decorView
                android.graphics.Bitmap.createBitmap(
                        v.width,
                        v.height,
                        android.graphics.Bitmap.Config.ARGB_8888,
                    )
                    .also { v.draw(android.graphics.Canvas(it)) }
            }
        File("build/graph-screens/sdk-${android.os.Build.VERSION.SDK_INT}")
            .apply { mkdirs() }
            .resolve(tag + ".png")
            .outputStream()
            .use { bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun sampleData(): GraphData {
        val file = File("src/test/resources/optional-a04.csv")
        if (file.exists()) return file.bufferedReader().use { readGraph(it, "A04-converted.csv") }
        val csv = buildString {
            appendLine(
                "Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)"
            )
            for (i in 0..4375) {
                val v = if (i >= 4373) .003 else (14666 + i % 27) / 1000.0
                appendLine("" + v + ",1,15,15," + i * .004 + "," + i * .00028 + "," + i * 1000)
            }
        }
        return readGraph(csv.reader(), "Test.csv")
    }

    @Test
    fun adjustYAxis() {
        val d = sampleData()
        rule.setContent { MaterialTheme { GraphViewer(d) {} } }
        rule.onNodeWithContentDescription("Y-axis menu").performClick()
        rule.onNodeWithText("Edit limits…").performClick()
        save("Limits")
        rule.onNodeWithContentDescription("Voltage Minimum").performTextReplacement("14.67")
        rule.onNodeWithContentDescription("Voltage Maximum").performTextReplacement("14.65")
        rule.onNodeWithText("Apply").assertIsNotEnabled()
        rule.onNodeWithContentDescription("Voltage Maximum").performTextReplacement("14.68")
        rule.onNodeWithText("Apply").performClick()
        rule.onNodeWithText("Y-axis •").assertIsDisplayed()
        save("YAxis")
        rule.onNodeWithContentDescription("Y-axis menu").performClick()
        rule.onNodeWithText("Full range").performClick()
        rule.onNodeWithContentDescription("Y-axis menu").performClick()
        rule.onNodeWithText("Restore limits").performClick()
        rule.onNodeWithText("Y-axis •").assertIsDisplayed()
        rule.onNodeWithContentDescription("Zoom in").performClick()
        rule.onNodeWithContentDescription("Y-axis menu").performClick()
        rule.onNodeWithText("Edit limits…").performClick()
        rule.onNodeWithContentDescription("Voltage Minimum").assertTextContains("14.67")
        rule.onNodeWithContentDescription("Zoom in Voltage").performClick()
        rule.onNodeWithText("Cancel").performClick()
        rule.onNodeWithContentDescription("Y-axis menu").performClick()
        rule.onNodeWithText("Edit limits…").performClick()
        rule.onNodeWithContentDescription("Voltage Minimum").assertTextContains("14.67")
        rule.onNodeWithContentDescription("Auto Voltage").performClick()
        rule.onNodeWithContentDescription("Zoom out Current").performClick()
        rule.onNodeWithText("Auto all").performClick()
        rule.onNodeWithText("Apply").performClick()
        rule.onNodeWithText("Y-axis").assertIsDisplayed()
    }

    @Test
    fun focused() {
        var saved = 0
        val d = sampleData()
        rule.setContent { MaterialTheme { GraphViewer(d, save = { saved++ }) {} } }
        rule.onNodeWithText("3 off scale").assertIsDisplayed()
        rule.onNodeWithText("Voltage").assertIsSelected()
        rule.onNodeWithText("Current").assertIsSelected()
        rule.onNodeWithText("Capacity").assertIsNotSelected()
        save("A04")
        rule.onNodeWithContentDescription("Y-axis menu").performClick()
        rule.onNodeWithText("Full range").performClick()
        rule.onNodeWithText("Y-axis: Full").assertIsDisplayed()
        save("A04full")
        rule.onNodeWithContentDescription("Y-axis menu").performClick()
        rule.onNodeWithText("Auto").performClick()
        rule.onNodeWithContentDescription("Measurement plot").performTouchInput {
            click(centerRight - Offset(3f, 0f))
        }
        rule.onNodeWithText("Sample 4376 of 4376").assertExists()
        rule.onNodeWithText("0.003 V").assertExists()
        rule.onNodeWithText("Save CSV").performClick()
        Assert.assertEquals(1, saved)
        rule.onNodeWithText("Capacity").performClick()
        rule.onNodeWithText("Resistance").performClick()
        rule.onNodeWithText("Power").assertIsSelected()
        save("A04six")
        rule.onNodeWithText("Voltage").performTouchInput { longClick() }
        rule.onNodeWithText("Current").assertIsNotSelected()
        rule.onNodeWithText("Voltage").assertIsSelected()
        rule.onNodeWithText("Voltage").performTouchInput { longClick() }
        rule.onNodeWithText("Current").assertIsSelected()
        rule.onNodeWithText("Resistance").assertIsSelected()
        rule.onNodeWithContentDescription("Recording timeline").performTouchInput {
            swipe(Offset(width * .22f, center.y), Offset(width * .73f, center.y), 300)
        }
        rule.onNodeWithText("Reset").assertIsEnabled()
        rule.onNodeWithText("Width").assertIsDisplayed()
        save("A04range")
        rule.onNodeWithText("Reset").performClick()
        rule.onNodeWithText("Reset").assertIsNotEnabled()
    }

    @Test
    @Config(qualifiers = "w892dp-h412dp-land-xxhdpi")
    fun landscape() {
        val d = sampleData()
        rule.setContent { MaterialTheme { GraphViewer(d, save = {}) {} } }
        rule.onNodeWithText("Voltage").assertIsDisplayed()
        rule.onNodeWithText("Save CSV").assertIsDisplayed()
        rule.onNodeWithContentDescription("Recording timeline").assertIsDisplayed()
        save("landscape")
        rule.onNodeWithText("Capacity").performClick()
        rule.onNodeWithText("Resistance").performClick()
        save("landscapeSix")
        rule.onNodeWithContentDescription("Zoom in").performClick()
        rule.onNodeWithText("Width").assertIsDisplayed()
        rule.onNode(hasText("Width") and hasText("36m 28s")).assertIsDisplayed()
        save("landscapeSpan")
    }

    @Test
    fun progressChangesDuringTransfer() {
        val transfer = MeterTransfer("A05.d")
        rule.mainClock.autoAdvance = false
        rule.setContent { MaterialTheme { TransferDialog(transfer) } }
        rule.mainClock.advanceTimeBy(500)
        rule.onNodeWithText("Checking recording").assertExists()
        transfer.report(996, 1126)
        rule.mainClock.advanceTimeBy(400)
        rule.onNodeWithText("88%").assertIsDisplayed()
        rule.onNodeWithText("996 of 1126 readings", substring = true).assertIsDisplayed()
        transfer.report(1028, 1126)
        rule.mainClock.advanceTimeBy(400)
        rule.onNodeWithText("91%").assertIsDisplayed()
        rule.onNodeWithText("Cancel").performClick()
        rule.mainClock.advanceTimeBy(400)
        Assert.assertTrue(transfer.cancelled)
        rule.onNodeWithText("Cancelling…").assertExists()
    }

    @Test fun switchModesKeepsSampleZoomAndExport() {
        val b = java.nio.ByteBuffer.allocate(16 * 8).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        for (wh in listOf(100, 200, 300, 0, 0, 0, 305, 310))
            b.putInt(11000000).putInt(-500000).putInt(-100).putInt(-wh)
        val samples = Samples(b.array(), 8)
        val preview = previewRecording(Recording("A07.d", 8, 1000, "key"), samples)
        val current = androidx.compose.runtime.mutableStateOf(preview.data)
        var saved: ByteArray? = null
        rule.setContent {
            MaterialTheme {
                GraphViewer(preview.data, comparison = current.value,
                    selectSeries = { current.value = preview.series(it) },
                    save = { saved = preview.csv }, openCsv = {}) {}
            }
        }
        rule.onNodeWithText("Uncertain Wh/Ah", substring = true).performClick()
        rule.onNodeWithContentDescription("Zoom in").performClick()
        rule.onNodeWithText("Raw").performClick()
        rule.onNodeWithText("Sample 4 of 8").assertIsDisplayed()
        rule.onNodeWithText("Reset").assertIsEnabled()
        rule.onNodeWithText("0.000000 Wh").assertIsDisplayed()
        save("CompareRaw")
        rule.onNodeWithText("Save CSV").performClick()
        Assert.assertArrayEquals(compatibleCSV(samples, 1000), saved)
        rule.onNodeWithText("Processed").performClick()
        rule.onNodeWithText("Sample 4 of 8").assertIsDisplayed()
        rule.onNodeWithText("0.000300 Wh").assertIsDisplayed()
        rule.onNodeWithText("Reset").assertIsEnabled()
        save("CompareProcessed")
        Assert.assertSame(preview.data, current.value)
        val raw = rawPreviewRecording(preview.recording, samples)
        Assert.assertSame(raw.data, raw.series(true))
        Assert.assertEquals(preview.data.rows[3].raw, raw.series(false).rows[3].raw)
    }

    @Test
    fun jumpToReset() {
        val b = java.nio.ByteBuffer.allocate(16 * 6).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        for (wh in listOf(0, 200, 300, 0, 10, 20)) b.putInt(11000000).putInt(-500000).putInt(-100).putInt(-wh)
        val data = Samples(b.array(), 6).rawGraph("A07.d", 1000) {}
        rule.setContent { MaterialTheme { GraphViewer(data, save = {}, openCsv = {}) {} } }
        rule.onNodeWithText("Jump to change", substring = true).performClick()
        rule.onNodeWithText("Sample 4 of 6").assertIsDisplayed()
        save("Raw")
    }

    @Test
    fun jumpToCorrectedSample() {
        val b = java.nio.ByteBuffer.allocate(16 * 6).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        for (wh in listOf(0, 200, 300, 0, 10, 20)) b.putInt(11000000).putInt(-500000).putInt(-100).putInt(-wh)
        val samples = Samples(b.array(), 6)
        val rec = Recording("A07.d", 6, 1000, "test")
        val data = previewRecording(rec, samples).data
        rule.setContent { MaterialTheme { GraphViewer(data, save = {}, openCsv = {}) {} } }
        rule.onNodeWithText("Adjusted Wh/Ah", substring = true).performClick()
        rule.onNodeWithText("Sample 4 of 6").assertIsDisplayed()
        rule.onNodeWithText("0.000300 Wh").assertIsDisplayed()
        save("Recovered")
    }

    @Test
    fun meterRow() {
        val r = Recording("A05.d", 1126, 1000, "test")
        var raw = 0
        var view = 0
        var export = 0
        rule.setContent { MaterialTheme { RecordingActions(r, {}, { view++ }, { raw++ }) { _, _ -> export++ } } }
        rule.onNodeWithText("View graph").performClick()
        rule.onNodeWithText("View raw graph").performClick()
        Assert.assertEquals(1, raw)
        Assert.assertEquals(1, view)
        Assert.assertEquals(0, export)
        rule.onNodeWithText("Save CSV").performClick()
        rule.onNodeWithText("Save to Downloads").performClick()
        Assert.assertEquals(1, export)
    }

    @Test
    fun viewer() {
        val csv = buildString {
            appendLine(
                "Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)"
            )
            var wh = 0.0
            var ah = 0.0
            for (i in 0..600) {
                val v = 11.987 + .02 * cos(i * .035)
                val a =
                    1 +
                        .13 * sin(i * .101) +
                        .055 * cos(i * .37) +
                        (if (i > 150 && i < 380) 1.05 else 0.0) +
                        .5 * exp(-((i - 279) / 12.0).pow(2))
                if (i > 0) {
                    wh += v * a / 3600
                    ah += a / 3600
                }
                appendLine(
                    String.format(
                        Locale.US,
                        "%.3f,%.3f,%.4f,%.4f,%.6f,%.6f,%d",
                        v,
                        a,
                        v * a,
                        v / a,
                        wh,
                        ah,
                        i * 1000,
                    )
                )
            }
        }
        val d = readGraph(csv.reader(), "Bench test.csv")
        rule.setContent {
            MaterialTheme(
                colorScheme =
                    lightColorScheme(
                        background = Color(0xfff1f5f4),
                        surface = Color.White,
                        onSurface = Color(0xff13292b),
                        onSurfaceVariant = Color(0xff506466),
                        primary = Color(0xff00695f),
                        onPrimary = Color.White,
                        primaryContainer = Color(0xffd5f4e9),
                    )
            ) {
                GraphViewer(d) {}
            }
        }
        fun checkTime(label: String, time: String) =
            rule.onNode(hasText(label) and hasText(time)).assertIsDisplayed()
        checkTime("Start", "0s")
        checkTime("End", "10m 0s")
        checkTime("Width", "10m 0s")
        rule.onNodeWithContentDescription("Zoom in").performClick()
        checkTime("Width", "5m 0s")
        rule.onNodeWithContentDescription("Zoom in").performClick()
        checkTime("Width", "2m 30s")
        rule.onNodeWithText("Reset").performClick()
        checkTime("Start", "0s")
        checkTime("End", "10m 0s")
        checkTime("Width", "10m 0s")
        save("viewer")
        fun sample() =
            rule
                .onNodeWithText("Sample ", substring = true)
                .fetchSemanticsNode()
                .config[androidx.compose.ui.semantics.SemanticsProperties.Text]
                .first()
                .text
        val before = sample()
        val canvasY =
            rule.onNodeWithContentDescription("Zoom in").fetchSemanticsNode().boundsInRoot.bottom +
                250f
        rule.onRoot().performTouchInput { swipe(Offset(420f, canvasY), Offset(990f, canvasY), 400) }
        val after = sample()
        Assert.assertNotEquals(before, after)
        rule.onNodeWithText(graphDuration((d.rows[after.split(' ')[1].toInt() - 1].ms + 500) / 1000)).assertIsDisplayed()
        val pos = after.split(' ')[1].toInt() - 1
        rule.onNodeWithText(d.rows[pos].raw[1] + " A").assertExists()
        rule.onNodeWithText("Current").performClick()
        rule.onNodeWithContentDescription("Reset").assertDoesNotExist()
        rule.onNodeWithText("Reset").assertIsNotEnabled()
        rule.onRoot().performTouchInput {
            down(0, Offset(520f, canvasY))
            down(1, Offset(760f, canvasY))
            for (i in 1..10) {
                updatePointerTo(0, Offset(520f - i * 20, canvasY))
                updatePointerTo(1, Offset(760f + i * 20, canvasY))
                move()
            }
            up(0)
            up(1)
        }
        rule.onNodeWithText("Reset").assertIsEnabled()
        rule.onNodeWithContentDescription("Previous sample").assertDoesNotExist()
        rule.onNodeWithContentDescription("Next sample").assertDoesNotExist()
        rule.onNodeWithContentDescription("Zoom in").performClick()
        save("viewerZoom")
        rule.onRoot().performTouchInput {
            down(0, Offset(345f, canvasY))
            down(1, Offset(535f, canvasY))
            for (i in 1..8) {
                updatePointerTo(0, Offset(345f + i * 50, canvasY))
                updatePointerTo(1, Offset(535f + i * 50, canvasY))
                move()
            }
            up(0)
            up(1)
        }
        save("viewerPan")
        rule.onNodeWithText("Reset").performClick()
        rule.onNodeWithText("Reset").assertIsNotEnabled()
    }
}
