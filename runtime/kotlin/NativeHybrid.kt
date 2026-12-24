package com.everweave.app.bard

import com.google.gson.*
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel
import java.security.MessageDigest

/** Transport only. All neural matrix operations and grammar proofs execute
 * inside libbardhybrid, not Kotlin and not Python. */
object NativeHybrid {
    init {
        val desktop = System.getProperty("bard.native.lib")
        if (desktop == null) System.loadLibrary("bardhybrid") else System.load(desktop)
    }
    external fun abiVersion(): Int
    external fun grammar(request: ByteBuffer, length: Int, output: ByteBuffer): Long
    external fun step(cfg: ByteBuffer, weights: ByteBuffer, spans: ByteBuffer,
        token: Int, position: Int, capacity: Int, k: ByteBuffer, v: ByteBuffer,
        hidden: ByteBuffer, logits: ByteBuffer, preNorm: ByteBuffer): Int
    external fun finalizeHidden(cfg: ByteBuffer, weights: ByteBuffer, spans: ByteBuffer,
        preNorm: ByteBuffer, hidden: ByteBuffer, logits: ByteBuffer): Int
    external fun head(op: Int, weights: ByteBuffer, spans: ByteBuffer, h: ByteBuffer,
        b: ByteBuffer?, c: ByteBuffer?, d: ByteBuffer?, output: ByteBuffer): Int
    external fun candidateRepr(embedding:ByteBuffer,tokens:ByteBuffer,n:Int,out:ByteBuffer):Int
    external fun kindAdd(kind:ByteBuffer,memory:ByteBuffer,types:ByteBuffer,rows:Int,out:ByteBuffer):Int
    external fun meanRows(values:ByteBuffer,rows:Int,cols:Int,out:ByteBuffer):Int
    external fun softmax(values:ByteBuffer,n:Int):Int
    external fun typedSearch(counts:ByteBuffer,total:Int,label:Int,out:ByteBuffer):Int
    external fun obligations(text:ByteBuffer,textN:Int,decoded:ByteBuffer,decodedN:Int,eosState:Int,canonicalNext:Int,slots:ByteBuffer,slotN:Int,out:ByteBuffer):Int
    external fun reader(weights: ByteBuffer, spans: ByteBuffer, embedding: ByteBuffer,
        hidden: ByteBuffer, mat: ByteBuffer, reps: ByteBuffer, features: ByteBuffer,
        valid: ByteBuffer, next: ByteBuffer, count: Int, mixed: ByteBuffer,
        neural: ByteBuffer, gate: ByteBuffer): Int
}
fun direct(bytes:Int):ByteBuffer = ByteBuffer.allocateDirect(bytes).order(ByteOrder.LITTLE_ENDIAN)
fun floats(values:FloatArray):ByteBuffer = direct(Math.multiplyExact(values.size,4)).apply { asFloatBuffer().put(values) }
fun readFloats(buf:ByteBuffer):FloatArray = FloatArray(buf.capacity()/4).also { buf.asFloatBuffer().get(it) }
private fun sha(f:File):String {
    val d=MessageDigest.getInstance("SHA-256")
    f.inputStream().use{ s -> val a=ByteArray(1 shl 20); while(true){val n=s.read(a);if(n<0)break;d.update(a,0,n)} }
    return d.digest().joinToString(""){"%02x".format(it.toInt() and 255)}
}
private fun parse(f:File)=JsonParser.parseString(f.readText()).asJsonObject
class HybridSnapshot(private val root:File) {
    val manifest=parse(File(root,"manifest.json"))
    private val layout=parse(File(root,"native-layout.json")).getAsJsonObject("layouts")
    private val components=manifest.getAsJsonObject("components")
    private val mapped=HashMap<String,ByteBuffer>()
    init {
        require(manifest["artifact_id"].asString=="BARD-HYBRID-20" && !manifest["production_approved"].asBoolean)
        require(NativeHybrid.abiVersion()==1)
        require(sha(File(root,"tokenizer.json"))==manifest["tokenizer_sha256"].asString)
    }
    val tokenizer by lazy { ByteBpeTokenizer.load(File(root,"tokenizer.json")) }
    fun module(name:String):Module {
        val spec=layout.getAsJsonObject(name) ?: error("unknown module")
        val component=spec["component"].asString
        val record=components.getAsJsonObject(component)
        val file=File(root,record["file"].asString).canonicalFile
        require(file.toPath().startsWith(root.canonicalFile.toPath()))
        val weights=mapped.getOrPut(component){
            require(sha(file)==record["sha256"].asString){"weight checksum mismatch: $component"}
            require(file.length()<=Int.MAX_VALUE && file.length()%2L==0L)
            RandomAccessFile(file,"r").use{ it.channel.map(FileChannel.MapMode.READ_ONLY,0,file.length()).order(ByteOrder.LITTLE_ENDIAN) }
        }
        val ordered=spec.getAsJsonArray("ordered")
        val spans=direct(Math.multiplyExact(ordered.size(),16))
        for(e in ordered){val t=e.asJsonObject;val o=t["offset"].asLong;val n=t["values"].asLong;require(o>=0 && n>0 && o<=weights.capacity()/2L && n<=weights.capacity()/2L-o);spans.putLong(o);spans.putLong(n)}
        spans.clear()
        return Module(name,weights,spans,spec.getAsJsonObject("config"),ordered)
    }
    fun grammar(packet:JsonObject):JsonObject {
        val raw=packet.toString().toByteArray(Charsets.UTF_8)
        val req=direct(raw.size).apply{put(raw);clear()}
        var out=direct(65536)
        var n=NativeHybrid.grammar(req,raw.size,out)
        require(n>0 && n<=4_000_000){"grammar unavailable or invalid packet: $n"}
        if(n>out.capacity()){out=direct(n.toInt());n=NativeHybrid.grammar(req,raw.size,out)}
        require(n>0 && n<=out.capacity())
        val bytes=ByteArray(n.toInt());out.get(bytes)
        return JsonParser.parseString(bytes.toString(Charsets.UTF_8)).asJsonObject
    }
    class Module(val name:String,val weights:ByteBuffer,val spans:ByteBuffer,val config:JsonObject?,private val ordered:JsonArray){
        fun session(capacity:Int):Session=Session(this,capacity)
        fun head(op:Int,h:FloatArray,b:FloatArray?=null,c:FloatArray?=null,d:FloatArray?=null,outputSize:Int):FloatArray{
            val out=direct(Math.multiplyExact(outputSize,4))
            check(NativeHybrid.head(op,weights,spans,floats(h),b?.let(::floats),c?.let(::floats),d?.let(::floats),out)==0){"native head failed: $name"}
            return readFloats(out)
        }
        fun embedding():ByteBuffer {
            require(name=="PROSE" || name=="GAME")
            val t=ordered[0].asJsonObject
            val o=Math.toIntExact(Math.multiplyExact(t["offset"].asLong,2L));val n=Math.toIntExact(Math.multiplyExact(t["values"].asLong,2L))
            val dup=weights.duplicate().order(ByteOrder.LITTLE_ENDIAN);dup.position(o);dup.limit(o+n)
            return dup.slice().order(ByteOrder.LITTLE_ENDIAN)
        }
    }
    class Session(private val mod:Module,val capacity:Int) {
        private val c=mod.config?:error("not backbone")
        private val width=c["width"].asInt; private val vocab=c["vocab"].asInt
        private val q=c["query_heads"].asInt;private val kv=c["kv_heads"].asInt;private val layers=c["layers"].asInt
        private val config=direct(28).apply{
            putInt(vocab);putInt(c["context"].asInt);putInt(width);putInt(layers);putInt(q);putInt(kv);putFloat(c["theta"].asFloat);clear()
        }
        private val bytes=Math.toIntExact(Math.multiplyExact(Math.multiplyExact(layers.toLong(),capacity.toLong()),2L*kv*(width/q)))
        private val k=direct(bytes);private val v=direct(bytes)
        private val h=direct(width*4);private val l=direct(vocab*4);private val pre=direct(width*4)
        var position=0;private set
        init{require(capacity in 1..c["context"].asInt)}
        data class Output(val hidden:FloatArray,val logits:FloatArray,val preNorm:FloatArray)
        fun step(token:Int):Output {
            require(position<capacity)
            check(NativeHybrid.step(config,mod.weights,mod.spans,token,position,capacity,k,v,h,l,pre)==0)
            position++
            return Output(readFloats(h),readFloats(l),readFloats(pre))
        }
        fun finalizeHidden(bridged:FloatArray):Output {
            require(bridged.size==width)
            check(NativeHybrid.finalizeHidden(config,mod.weights,mod.spans,floats(bridged),h,l)==0)
            return Output(readFloats(h),readFloats(l),bridged)
        }
        fun reset(){position=0}
    }
}
