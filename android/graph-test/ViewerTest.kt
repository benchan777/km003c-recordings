package com.km003c.recordings

import androidx.compose.material3.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import java.io.File
import java.util.Locale
import kotlin.math.*
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.*

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h892dp-xxhdpi")
class ViewerTest {
    @get:Rule val rule = createAndroidComposeRule<androidx.activity.ComponentActivity>()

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
        File("build/graph-screens")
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
    fun focused() {
        var saved = 0
        val d = sampleData()
        rule.setContent { MaterialTheme { GraphViewer(d, save = { saved++ }) {} } }
        rule.onNodeWithText("3 off scale").assertIsDisplayed()
        rule.onNodeWithText("Voltage").assertIsSelected()
        rule.onNodeWithText("Current").assertIsSelected()
        rule.onNodeWithText("Capacity").assertIsNotSelected()
        save("A04")
        rule.onNodeWithText("Full range").performClick()
        rule.onNodeWithText("All readings shown").assertIsDisplayed()
        save("A04full")
        rule.onNodeWithText("Focus scale").performClick()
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

    @Test
    fun meterRow() {
        val r = Recording("A05.d", 1126, 1000, "test")
        var view = 0
        var export = 0
        rule.setContent { MaterialTheme { RecordingRow(r, true, { view++ }, { export++ }) } }
        rule.onNodeWithText("View graph").performClick()
        Assert.assertEquals(1, view)
        Assert.assertEquals(0, export)
        rule.onNodeWithText("Export").performClick()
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
        val previous = sample().split(' ')[1].toInt()
        rule.onNodeWithContentDescription("Next sample").performClick()
        Assert.assertEquals(previous + 1, sample().split(' ')[1].toInt())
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
