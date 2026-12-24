package com.everweave.app.bard
import java.nio.ByteBuffer
fun main() {
    check(NativeHybrid.abiVersion()==1)
    val req="""{"seed":1958,"bag":["the","old","knight","carries","the","lantern"],"labels":{"Sn":[{"id":1,"word":"knight"},{"id":2,"word":"lantern"}],"F":{"id":1,"word":"carries","actor":1,"object":2},"Mn":[{"id":1,"word":"old","x":1,"target":"entity"}],"Fr":false}}""".toByteArray()
    val b=direct(req.size).apply{put(req);clear()};val o=direct(65536)
    val n=NativeHybrid.grammar(b,req.size,o);check(n>0)
    val raw=ByteArray(n.toInt());o.get(raw);check(raw.toString(Charsets.UTF_8).contains("\"matches\":5"))
    // Tiny mathematical fixture matches Zig test; no fake checkpoint.
    val config=direct(28).apply{putInt(2);putInt(2);putInt(2);putInt(1);putInt(1);putInt(1);putFloat(10000f);clear()}
    val sizes=intArrayOf(4,2,2,2,2,4,8,4,16,16,2,2)
    val spans=direct(12*16);val w=direct(sizes.sum()*2);var off=0L
    sizes.forEachIndexed{i,j->spans.putLong(off);spans.putLong(j.toLong());if(i==1||i==3||i==10)repeat(j){w.putShort(((off+it)*2).toInt(),0x3c00.toShort())};off+=j}
    w.putShort(0,0x3c00.toShort());w.putShort(2,0xbc00.toShort());w.putShort(4,0xbc00.toShort());w.putShort(6,0x3c00.toShort())
    spans.clear();w.clear()
    val k=direct(8);val v=direct(8);val h=direct(8);val log=direct(8);val pre=direct(8)
    check(NativeHybrid.step(config,w,spans,0,0,2,k,v,h,log,pre)==0)
    check(readFloats(log)[0]>1.99)
    check(NativeHybrid.step(config,w,spans,1,1,2,k,v,h,log,pre)==0)
    check(readFloats(log)[1]>1.99)
    check(NativeHybrid.step(config,w,spans,1,2,2,k,v,h,log,pre)!=0)
    println("JNI grammar + tiny backbone + cache bounds passed")
}
