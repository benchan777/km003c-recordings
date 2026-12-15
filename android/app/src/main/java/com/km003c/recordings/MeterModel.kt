package com.km003c.recordings

import android.app.Application
import android.app.PendingIntent
import android.content.*
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import androidx.compose.runtime.*
import androidx.core.content.ContextCompat
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.*
import org.json.JSONArray
import java.io.IOException
import java.io.OutputStream
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

object Bridge {
    init { System.loadLibrary("kmphone") }
    external fun read(fd:Int, key:String, raw:Boolean):ByteArray
}

data class Recording(val name:String,val count:Int,val ms:Int,val key:String)
data class Saved(val name:String,val uri:Uri,val mime:String)
data class Decision(val recording:Recording,val samples:Samples,val suggested:Int)

class MeterModel(private val app:Application): AndroidViewModel(app) {
    private val usb=app.getSystemService(UsbManager::class.java)
    private val permission=app.packageName+".USB_GRANT"
    var meter by mutableStateOf<UsbDevice?>(null); private set
    var granted by mutableStateOf(false); private set
    var entries by mutableStateOf<List<Recording>?>(null); private set
    var status by mutableStateOf<String?>(null); private set
    var progress by mutableFloatStateOf(0f); private set
    var problem by mutableStateOf<String?>(null)
    var last by mutableStateOf<Saved?>(null)
    var decision by mutableStateOf<Decision?>(null)
    var graph by mutableStateOf<GraphData?>(null); private set
    fun closeGraph() { graph=null }
    fun openGraph(uri:Uri, filename:String?=null)=runTask("Opening CSV…"){
        graph=withContext(Dispatchers.IO){
            val resolver=app.contentResolver
            val name=filename ?: runCatching {
                val column=android.provider.OpenableColumns.DISPLAY_NAME
                resolver.query(uri,arrayOf(column),null,null,null)?.use {
                    if(it.moveToFirst())it.getString(0) else null
                }
            }.getOrNull() ?: "Recording.csv"
            val stream=resolver.openInputStream(uri) ?: error("Unable to open this CSV. Select the file again.")
            stream.bufferedReader().use { readGraph(it,name) }
        }
    }
    private var awaiting:String?=null
    private var generation=0
    private val receiver=object:BroadcastReceiver(){
        override fun onReceive(context:Context,intent:Intent){
            if(intent.action==permission){
                val expected=awaiting ?: return
                awaiting=null
                sync()
                if(meter?.deviceName==expected && !granted)
                    problem="USB access was declined. Tap Allow USB access to try again."
            } else sync()
        }
    }
    init {
        val filter=IntentFilter(permission).apply {
            addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        ContextCompat.registerReceiver(app,receiver,filter,ContextCompat.RECEIVER_NOT_EXPORTED)
    }
    override fun onCleared(){ app.unregisterReceiver(receiver) }

    fun sync(refresh:Boolean=false){
        try {
            val devices=usb.deviceList.values.filter{it.vendorId==0x5fc9 && it.productId==0x0063}
            val next=devices.singleOrNull()
            val allowed=next!=null && usb.hasPermission(next)
            val changed=next?.deviceName!=meter?.deviceName || allowed!=granted
            if(changed){
                generation++
                meter=next
                granted=allowed
                entries=null
                problem=null
                awaiting=null
            }
            if(devices.size>1) { problem="Connect one KM003C at a time.";return }
            if(!changed && !refresh) return
            if(next==null){
                if(refresh) problem="No KM003C found. Check the cable and use the HID/PC port."
            } else if(allowed && status==null && decision==null) load(next)
            else if(!allowed && refresh) {
                awaiting=next.deviceName
                val pi=PendingIntent.getBroadcast(app,0,Intent(permission).setPackage(app.packageName),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                usb.requestPermission(next,pi)
            }
        } catch(e:Exception){problem=e.message ?: "Unable to access USB."}
    }

    private fun runTask(label:String, job:suspend ()->Unit){
        if(status!=null)return
        val start=generation
        status=label
        progress=0f
        problem=null
        viewModelScope.launch {
            try{job()}
            catch(e:CancellationException){throw e}
            catch(e:LinkageError){problem="Could not load the ARM64 USB library. "+e.message}
            catch(e:Exception){
                val msg=e.message ?: "Failed to read recording."
                problem=if(msg.contains("final accumulators")) "Raw JSON requires matching final counters. Choose CSV to calculate totals from the samples." else msg
            } finally {
                status=null
                progress=0f
                if(start!=generation && granted && decision==null)sync(true)
            }
        }
    }

    private suspend fun fetch(d:UsbDevice,key:String="",raw:Boolean=false):ByteArray {
        val start=generation
        for(attempt in 0..1){
            try {
                check(start==generation){"Meter disconnected. Reconnect and refresh."}
                val bytes=withContext(Dispatchers.IO){
                    val connection=usb.openDevice(d) ?: throw IOException("Could not open the meter. Reconnect and allow USB access.")
                    try {Bridge.read(connection.fileDescriptor,key,raw)}
                    finally {connection.close()}
                }
                check(start==generation){"USB connection changed. Refresh and retry."}
                return bytes
            } catch(e:IOException){
                val msg=e.message.orEmpty()
                if(attempt==1 || !(msg.contains("timeout",true)||msg.contains("timed out",true)))throw e
                status="Retrying USB transfer…"
                delay(1000)
            }
        }
        error("Transfer failed.")
    }
    private fun load(d:UsbDevice)=runTask("Reading recordings…"){
        val rows=JSONArray(fetch(d).decodeToString())
        entries=List(rows.length()){i->
            val m=rows.getJSONObject(i)
            Recording(m.getString("name"),m.getInt("count"),m.getInt("ms"),m.getString("key"))
        }
    }
    fun export(r:Recording,raw:Boolean,override:Int?){
        val d=meter ?:return
        if(entries?.contains(r)!=true || !granted) {problem="Refresh the recording list and try again.";return}
        runTask("Downloading ${r.name}…"){
            last=null
            val bytes=fetch(d,r.key,raw)
            if(raw) {
                status="Saving JSON…"
                last=withContext(Dispatchers.IO){ save(r,true){it.write(bytes)} }
            } else {
                val s=Samples(bytes,r.count)
                val hint=if(override==null)withContext(Dispatchers.Default){s.suggestedMs()} else null
                if(hint!=null && hint!=r.ms) decision=Decision(r,s,hint)
                else convert(r,s,override ?: r.ms)
            }
        }
    }
    fun resolve(ms:Int){
        val c=decision ?:return
        decision=null
        runTask("Converting CSV…"){convert(c.recording,c.samples,ms)}
    }
    private suspend fun convert(r:Recording,s:Samples,ms:Int){
        status="Converting ${r.count} readings…"
        last=withContext(Dispatchers.IO) {
            save(r,false){stream->
                val writer=stream.bufferedWriter()
                s.write(writer,ms){p->viewModelScope.launch { if(status!=null)progress=p }}
                writer.flush()
            }
        }
    }
    private fun save(r:Recording,raw:Boolean,write:(OutputStream)->Unit):Saved {
        val base=r.name.substringBefore('.').replace(Regex("[^A-Za-z0-9_-]"),"").ifEmpty{"Recording"}
        val stamp=LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss",java.util.Locale.US))
        val name="$base-$stamp"+if(raw)"-raw.json" else "-converted.csv"
        val mime=if(raw)"application/json" else "text/csv"
        val resolver=app.contentResolver
        val values=ContentValues().apply{
            put(MediaStore.MediaColumns.DISPLAY_NAME,name)
            put(MediaStore.MediaColumns.MIME_TYPE,mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH,Environment.DIRECTORY_DOWNLOADS+"/KM003C/")
            put(MediaStore.MediaColumns.IS_PENDING,1)
        }
        val uri=resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,values) ?: error("Could not create a file in Downloads.")
        try{
            (resolver.openOutputStream(uri) ?: error("Could not open Downloads.")).use(write)
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING,0)
            check(resolver.update(uri,values,null,null)==1){"Could not publish file to Downloads."}
            return Saved(name,uri,mime)
        } catch(e:Exception){
            runCatching { resolver.delete(uri,null,null) }
            throw e
        }
    }
}
