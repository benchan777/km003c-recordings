package com.km003c.recordings
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.geometry.Offset
import androidx.compose.material3.*
import androidx.compose.ui.graphics.Color
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.*
import java.io.File
import java.util.Locale
import kotlin.math.*

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk=[34], qualifiers="w412dp-h892dp-xxhdpi")
class ViewerTest{
    @get:Rule val rule=createAndroidComposeRule<androidx.activity.ComponentActivity>()
    private fun save(tag:String){
        rule.waitForIdle()
        val bitmap=rule.runOnIdle{
            val v=rule.activity.window.decorView
            android.graphics.Bitmap.createBitmap(v.width,v.height,android.graphics.Bitmap.Config.ARGB_8888).also{
                v.draw(android.graphics.Canvas(it))
            }
        }
        File("build/graph-screens").apply{mkdirs()}.resolve(tag+".png").outputStream().use{bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG,100,it)}
    }
    @Test fun viewer(){
        val csv=buildString{
            appendLine("Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)")
            var wh=0.0
            var ah=0.0
            for(i in 0..600){
                val v=11.987+.02*cos(i*.035)
                val a=1+.13*sin(i*.101)+.055*cos(i*.37)+(if(i>150 && i<380)1.05 else 0.0)+.5*exp(-((i-279)/12.0).pow(2))
                if(i>0){wh+=v*a/3600;ah+=a/3600}
                appendLine(String.format(Locale.US,"%.3f,%.3f,%.4f,%.4f,%.6f,%.6f,%d",v,a,v*a,v/a,wh,ah,i*1000))
            }
        }
        val d=readGraph(csv.reader(),"Bench test.csv")
        rule.setContent {
            MaterialTheme(colorScheme=lightColorScheme(background=Color(0xfff1f5f4),surface=Color.White,onSurface=Color(0xff13292b),
                onSurfaceVariant=Color(0xff506466),primary=Color(0xff00695f),onPrimary=Color.White,primaryContainer=Color(0xffd5f4e9))){
                GraphViewer(d){}
            }
        }
        save("viewer")
        fun sample()=rule.onNodeWithText("Sample ",substring=true).fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsProperties.Text].first().text
        val before=sample()
        val canvasY=rule.onNodeWithContentDescription("Zoom in").fetchSemanticsNode().boundsInRoot.bottom+250f
        rule.onRoot().performTouchInput {swipe(Offset(420f,canvasY),Offset(990f,canvasY),400)}
        val after=sample()
        Assert.assertNotEquals(before,after)
        val pos=after.split(' ')[1].toInt()-1
        rule.onNodeWithText(d.rows[pos].raw[1]+" A").assertExists()
        rule.onNodeWithText("Current").performClick()
        rule.onNodeWithContentDescription("Reset").assertDoesNotExist()
        rule.onNodeWithText("Reset").assertIsNotEnabled()
        rule.onRoot().performTouchInput {
            down(0,Offset(520f,canvasY))
            down(1,Offset(760f,canvasY))
            for(i in 1..10){
                updatePointerTo(0,Offset(520f-i*20,canvasY))
                updatePointerTo(1,Offset(760f+i*20,canvasY))
                move()
            }
            up(0);up(1)
        }
        rule.onNodeWithText("Reset").assertIsEnabled()
        val previous=sample().split(' ')[1].toInt()
        rule.onNodeWithContentDescription("Next sample").performClick()
        Assert.assertEquals(previous+1,sample().split(' ')[1].toInt())
        rule.onNodeWithContentDescription("Zoom in").performClick()
        save("viewerZoom")
        rule.onRoot().performTouchInput {
            down(0,Offset(345f,canvasY))
            down(1,Offset(535f,canvasY))
            for(i in 1..8){
                updatePointerTo(0,Offset(345f+i*50,canvasY))
                updatePointerTo(1,Offset(535f+i*50,canvasY))
                move()
            }
            up(0);up(1)
        }
        save("viewerPan")
        rule.onNodeWithText("Reset").performClick()
        rule.onNodeWithText("Reset").assertIsNotEnabled()
    }
}
