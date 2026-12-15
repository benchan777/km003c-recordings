package com.km003c.recordings

import android.graphics.Paint
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.*
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.input.pointer.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import java.util.Locale
import kotlin.math.*

private val Sea=Color(0xff103336)
private val Trace=Color(0xff76efd1)
private val Cursor=Color(0xffffc56b)
private val Pale=Color(0xffbcd4d2)
private val windowSaver=listSaver<Viewport,Double>({listOf(it.start,it.width)},{Viewport(it[0],it[1])})

@Composable
fun TraceIcon(color:Color) {
    Canvas(Modifier.size(28.dp)){
        val k=size.width/28
        val path=Path().apply{
            moveTo(1*k,19*k);lineTo(8*k,12*k);lineTo(13*k,17*k)
            lineTo(20*k,6*k);lineTo(27*k,11*k)
        }
        drawPath(path,color,style=Stroke(2.4f*k,cap=StrokeCap.Round,join=StrokeJoin.Round))
        drawLine(color.copy(alpha=.4f),Offset(k,24*k),Offset(27*k,24*k),2*k)
    }
}

@Composable
fun GraphViewer(data:GraphData,close:()->Unit) {
    BackHandler(onBack=close)
    var metric by rememberSaveable { mutableStateOf(Metric.POWER) }
    var selected by rememberSaveable { mutableIntStateOf(data.rows.indices.maxBy { data.rows[it].values[Metric.POWER.column] }) }
    var window by rememberSaveable(stateSaver=windowSaver) { mutableStateOf(data.full) }
    val colors=MaterialTheme.colorScheme
    val point=data.rows[selected]
    var fullRange by rememberSaveable(metric){mutableStateOf(false)}
    val visible=remember(data,window){data.visible(window)}
    val scale=remember(data,visible,metric){
        graphScale(DoubleArray(visible.last-visible.first+1){data.rows[visible.first+it].values[metric.column]})
    }
    val focused=!fullRange && scale.outside>0
    fun change(next:Viewport) {
        if(window==next)return
        window=next
        selected=selected.coerceIn(data.visible(next))
    }
    fun zoom(factor:Float) {
        val at=window.fraction(point.ms)
        change(data.transform(window,factor,at,at))
    }
    fun step(by:Int) {
        selected=(selected+by).coerceIn(data.rows.indices)
        if(selected !in data.visible(window))window=data.centered(selected,window)
    }
    val zoomIn=window.width>data.minSpan
    val zoomOut=window.width<data.full.width
    Surface(color=colors.background,contentColor=colors.onSurface,modifier=Modifier.fillMaxSize()){
        Box(Modifier.safeDrawingPadding(),contentAlignment=Alignment.TopCenter){
            Column(Modifier.widthIn(max=860.dp).fillMaxWidth().verticalScroll(rememberScrollState())
                    .padding(16.dp,8.dp,16.dp,24.dp),verticalArrangement=Arrangement.spacedBy(12.dp)){
                Row(verticalAlignment=Alignment.CenterVertically) {
                    IconButton(onClick=close){Icon(Icons.AutoMirrored.Filled.ArrowBack,"Back to recordings")}
                    Column(Modifier.weight(1f)){
                        Text("CSV graph",style=MaterialTheme.typography.titleLarge,fontWeight=FontWeight.Bold)
                        Text(data.name,color=colors.onSurfaceVariant,maxLines=1,overflow=TextOverflow.Ellipsis,fontSize=13.sp)
                    }
                    TextButton(onClick={change(data.full)},enabled=zoomOut){Text("Reset")}
                }
                Surface(shape=RoundedCornerShape(22.dp),color=Sea,contentColor=Color.White) {
                    Column(Modifier.padding(horizontal=14.dp,vertical=8.dp)) {
                        Row(verticalAlignment=Alignment.CenterVertically,modifier=Modifier.fillMaxWidth()) {
                            Column(Modifier.weight(1f).padding(start=3.dp)){
                                Text(metric.title, fontSize=13.sp,color=Pale)
                                Text(point.raw[metric.column]+" "+metric.unit,fontSize=23.sp,
                                    fontWeight=FontWeight.SemiBold,color=Trace)
                            }
                            IconButton(onClick={zoom(.5f)},enabled=zoomOut,modifier=Modifier.semantics{contentDescription="Zoom out"}){
                                Canvas(Modifier.size(24.dp)){drawLine(if(zoomOut)Trace else Pale.copy(alpha=.45f),
                                    Offset(size.width*.2f,center.y),Offset(size.width*.8f,center.y),2.dp.toPx())}
                            }
                            IconButton(onClick={zoom(2f)},enabled=zoomIn){
                                Icon(Icons.Default.Add,"Zoom in",tint=if(zoomIn)Trace else Pale.copy(alpha=.45f))
                            }
                        }
                        val gestures=Modifier.pointerInput(data){
                            awaitEachGesture {
                                val first=awaitFirstDown(requireUnconsumed=false)
                                first.consume()
                                fun at(x:Float)=((x-56.dp.toPx())/(size.width-68.dp.toPx()).coerceAtLeast(1f)).coerceIn(0f,1f)
                                fun select(x:Float) {
                                    selected=data.nearest(window.time(at(x))).coerceIn(data.visible(window))
                                }
                                val original=selected
                                select(first.position.x)
                                var multi=false
                                do {
                                    val event=awaitPointerEvent()
                                    val fingers=event.changes.count{it.pressed}
                                    if(fingers>=2) {
                                        if(!multi)selected=original
                                        multi=true
                                        val prev=event.calculateCentroid(useCurrent=false)
                                        val now=event.calculateCentroid(useCurrent=true)
                                        if(prev.isSpecified && now.isSpecified)
                                            change(data.transform(window,event.calculateZoom(),at(prev.x),at(now.x)))
                                    } else if(!multi && fingers==1)select(event.changes.first{it.pressed}.position.x)
                                    event.changes.forEach{it.consume()}
                                } while(event.changes.any{it.pressed})
                            }
                        }
                        Plot(data,metric,window,selected,gestures,if(focused)scale else null)
                        Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
                            IconButton(onClick={step(-1)},enabled=selected>0) {
                                Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft,"Previous sample",tint=if(selected>0)Trace else Pale.copy(alpha=.45f))
                            }
                            Column(Modifier.weight(1f),horizontalAlignment=Alignment.CenterHorizontally) {
                                Text(elapsed(point.ms),color=Cursor,fontSize=18.sp,fontWeight=FontWeight.SemiBold)
                                Text("Sample "+(selected+1)+" of "+data.rows.size,color=Pale,fontSize=12.sp)
                            }
                            IconButton(onClick={step(1)},enabled=selected<data.rows.lastIndex){
                                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight,"Next sample",tint=if(selected<data.rows.lastIndex)Trace else Pale.copy(alpha=.45f))
                            }
                        }
                        if(scale.outside>0){
                            Row(Modifier.fillMaxWidth().padding(horizontal=5.dp),verticalAlignment=Alignment.CenterVertically){
                                Text(if(focused)scale.label else "All readings shown",color=if(focused)Cursor else Pale,
                                    fontSize=13.sp,modifier=Modifier.weight(1f))
                                TextButton(onClick={fullRange=!fullRange}) {
                                    Text(if(focused)"Full range" else "Focus scale",color=Trace)
                                }
                            }
                        }
                    }
                }
                Text("Drag to inspect. Pinch to zoom or slide two fingers to pan.",fontSize=13.sp,
                    lineHeight=18.sp,color=colors.onSurfaceVariant,modifier=Modifier.padding(horizontal=4.dp))
                Text("Measurements at "+point.ms+" ms",fontWeight=FontWeight.SemiBold,modifier=Modifier.padding(start=4.dp))
                Metric.entries.chunked(2).forEach { pair->
                    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                        for(m in pair){
                            val active=metric==m
                            Surface(onClick={metric=m},modifier=Modifier.weight(1f).semantics{this.selected=active},
                                color=if(active)colors.primaryContainer else colors.surface,contentColor=colors.onSurface,
                                shape=RoundedCornerShape(16.dp),border=if(active)BorderStroke(1.5.dp,colors.primary)else null){
                                Column(Modifier.padding(horizontal=14.dp,vertical=10.dp)){
                                    Row(verticalAlignment=Alignment.CenterVertically) {
                                        Text(m.title,fontSize=13.sp,color=if(active)colors.primary else colors.onSurfaceVariant,
                                            modifier=Modifier.weight(1f))
                                        if(active)Canvas(Modifier.size(7.dp)){drawCircle(if(colors.surface==Color.White)Color(0xff00695f) else Trace)}
                                    }
                                    Text(point.raw[m.column]+" "+m.unit,fontWeight=FontWeight.SemiBold,fontSize=16.sp)
                                }
                            }
                        }
                    }
                }
                Text("Tap any measurement to plot it. Values come from the selected CSV row.",
                    color=colors.onSurfaceVariant,style=MaterialTheme.typography.bodySmall,modifier=Modifier.padding(horizontal=4.dp))
            }
        }
    }
}

private fun axis(v:Double):String {
    if(v==0.0)return "0"
    if(abs(v)<.000001 || abs(v)>=100000)return String.format(Locale.US,"%.5g",v).replace("e+","e")
    return String.format(Locale.US,"%.9f",v).trimEnd('0').trimEnd('.')
}

// Only rebuild the trace when the time window, metric, or canvas size changes.
// The cursor overlay can move independently across all 65,535 source samples.
@Composable
private fun Plot(data:GraphData,metric:Metric,window:Viewport,selected:Int,gestures:Modifier,focus:GraphScale?){
    val column=metric.column
    val visible=remember(data,window){data.visible(window)}
    val bounds=remember(data,column,window,focus){
        val lo=focus?.low ?: visible.minOf{data.rows[it].values[column]}
        val hi=focus?.high ?: visible.maxOf{data.rows[it].values[column]}
        val pad=if(lo==hi)max(.001,abs(lo)*.05) else (hi-lo)*.075
        (lo-pad) to (hi+pad)
    }
    fun normalized(i:Int)=((bounds.second-data.rows[i].values[column])/(bounds.second-bounds.first)).toFloat()
    val fraction=if(data.rows.size==1).5f else window.fraction(data.rows[selected].ms)
    val y=normalized(selected)
    val trace=remember(data,column,window,focus){
        Modifier.drawWithCache {
            val left=56.dp.toPx()
            val w=(size.width-left-12.dp.toPx()).coerceAtLeast(1f)
            val top=18.dp.toPx()
            val h=size.height-top-32.dp.toPx()
            val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Pale.toArgb();textSize=11.dp.toPx()}
            val path=Path()
            val marks=Path()
            var markAt=-100f
            var markDirection=0
            // Preserve vertical spikes even where many samples map to one pixel.
            var bucket=-1
            var lower=0f
            var upper=0f
            var lastY=0f
            var lastX=0f
            fun finishBucket(){
                if(lower<upper){path.lineTo(lastX,lower);path.lineTo(lastX,upper);path.lineTo(lastX,lastY)}
            }
            for(i in visible){
                val x=left+if(data.rows.size==1)w/2 else window.fraction(data.rows[i].ms)*w
                val ratio=normalized(i)
                val dy=top+h*ratio.coerceIn(0f,1f)
                if(ratio<0f || ratio>1f){
                    val sign=if(ratio>1f)1 else -1
                    if(sign!=markDirection || x-markAt>=8.dp.toPx()){
                        val d=4.dp.toPx()
                        marks.moveTo(x-d,dy+sign*d)
                        marks.lineTo(x+d,dy+sign*d)
                        marks.lineTo(x,dy+sign*3*d)
                        marks.close()
                        markAt=x;markDirection=sign
                    }
                }
                if(x.toInt()!=bucket){
                    if(bucket<0)path.moveTo(x,dy) else {finishBucket();path.lineTo(x,dy)}
                    bucket=x.toInt()
                    lower=dy;upper=dy
                }else {lower=min(lower,dy);upper=max(upper,dy)}
                lastY=dy;lastX=x
            }
            finishBucket()
            val area=Path().apply{
                addPath(path)
                lineTo(lastX,top+h)
                lineTo(left+window.fraction(data.rows[visible.first].ms)*w,top+h)
                close()
            }
            val shade=Brush.verticalGradient(listOf(Trace.copy(alpha=.23f),Trace.copy(alpha=0f)),top,top+h)
            // Give the grid simple increments while retaining full CSV precision in the cards.
            val span=bounds.second-bounds.first
            val decade=10.0.pow(floor(log10(span/4)))
            val step=listOf(1.0,1.5,2.0,2.5,3.0,4.0,5.0,6.0,8.0,10.0)
                .minBy{abs(4.0-span/(it*decade))}*decade
            val first=ceil(bounds.first/step)
            val ticks=(0..6).map{(first+it)*step}.filter{it<=bounds.second}.map{
                (top+h*((bounds.second-it)/span).toFloat()) to axis(it)
            }
            val times=(0..2).map{elapsed((window.start+window.width*it/2).roundToLong(),window.width<30000)}
            onDrawBehind {
                val canvas=drawContext.canvas.nativeCanvas
                for((dy,label) in ticks){
                    drawLine(Pale.copy(alpha=.18f),Offset(left,dy),Offset(left+w,dy),1.dp.toPx())
                    paint.textAlign=Paint.Align.RIGHT
                    paint.textScaleX=1f
                    paint.textScaleX=min(1f,(left-6.dp.toPx())/paint.measureText(label))
                    canvas.drawText(label,left-6.dp.toPx(),dy+4.dp.toPx(),paint)
                }
                paint.textScaleX=1f
                for(i in 0..2){
                    if(data.rows.size==1 && i!=1)continue
                    if(i==1 && data.rows.size>1 && (window.width<=1.0 || times.maxOf{paint.measureText(it)}*3.2>w))continue
                    val dx=left+w*i/2
                    drawLine(Pale.copy(alpha=.14f),Offset(dx,top),Offset(dx,top+h),1.dp.toPx())
                    paint.textAlign=when(i){0->Paint.Align.LEFT;1->Paint.Align.CENTER;else->Paint.Align.RIGHT}
                    canvas.drawText(if(data.rows.size==1) elapsed(data.rows.first().ms) else times[i],dx,top+h+19.dp.toPx(),paint)
                }
                if(visible.first!=visible.last)drawPath(area,shade)
                drawPath(path,Trace,style=Stroke(1.8.dp.toPx(),cap=StrokeCap.Round,join=StrokeJoin.Round))
                drawPath(marks,Cursor)
            }
        }
    }
    Canvas(Modifier.fillMaxWidth().height(222.dp).then(gestures).then(trace)){
        val x=56.dp.toPx()+fraction*(size.width-68.dp.toPx())
        val top=18.dp.toPx()
        val bottom=size.height-32.dp.toPx()
        val pos=Offset(x,top+(bottom-top)*y.coerceIn(0f,1f))
        drawLine(Cursor,Offset(x,top-5.dp.toPx()),Offset(x,bottom),1.3.dp.toPx())
        drawCircle(Cursor.copy(alpha=.22f),11.dp.toPx(),pos)
        drawCircle(Sea,7.dp.toPx(),pos)
        drawCircle(Cursor,4.8.dp.toPx(),pos)
    }
}
