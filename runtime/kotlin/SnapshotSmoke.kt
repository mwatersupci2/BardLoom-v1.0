package com.everweave.app.bard
import com.google.gson.*
import java.io.File
import kotlin.math.abs

private fun array(e:JsonElement):FloatArray = if(e.isJsonArray) e.asJsonArray.flatMap{array(it).asIterable()}.toFloatArray() else floatArrayOf(e.asFloat)
private fun maxError(got:FloatArray,expected:FloatArray):Float{
    require(got.size==expected.size)
    return got.indices.maxOf{abs(got[it]-expected[it])}
}
private fun argmax(x:FloatArray):Int=x.indices.maxBy{x[it]}
fun main(args:Array<String>){
    val root=File(args.single());val snap=HybridSnapshot(root)
    val ref=JsonParser.parseString(File(root,"gpu-reference.json").readText()).asJsonObject
    val results=JsonObject()
    for(name in listOf("GAME","PROSE")){
        val m=snap.module(name);val s=m.session(4);val records=JsonArray()
        for(row in ref.getAsJsonObject("backbones").getAsJsonArray(name)){
            val r=row.asJsonObject;val out=s.step(r["id"].asInt);val target=array(r["logits"])
            val err=maxError(out.logits,target);check(err<0.002f && argmax(out.logits)==argmax(target))
            records.add(JsonObject().apply{addProperty("id",r["id"].asInt);addProperty("maxLogitError",err);addProperty("argmaxMatch",true)})
        }
        results.add(name,records)
    }
    val h=ref.getAsJsonObject("heads")
    for(name in listOf("WRITER_ADAPTER","BRIDGE_FORWARD","BRIDGE_REVERSE","N_HEAD","NEURAL_SELECTOR","TRI_STATE")){
        val r=h.getAsJsonObject(name);val m=snap.module(name);val hs=array(r["h"]);val expected=array(r["out"])
        val out=when(name){
            "WRITER_ADAPTER"->m.head(1,hs,outputSize=768)
            "BRIDGE_FORWARD","BRIDGE_REVERSE"->m.head(2,hs,array(r["memory"]),outputSize=768)
            "N_HEAD"->m.head(3,hs,array(r["beat"]),outputSize=4)
            "NEURAL_SELECTOR"->m.head(4,hs,array(r["words"]),array(r["priorities"]),array(r["n"]),8)
            else->m.head(5,hs,array(r["candidate"]),array(r["evidence"]),outputSize=3)
        }
        val err=maxError(out,expected);check(err<0.002f && argmax(out)==argmax(expected))
        results.addProperty(name,err)
    }
    val reader=snap.module("READER_HYBRID20");val emb=snap.module("PROSE").embedding()
    for(name in listOf("reader_valid","reader_abstain")){
        val r=h.getAsJsonObject(name);val valid=r.getAsJsonArray("valid");val count=valid.size()
        val mask=direct(count);valid.forEach{mask.put(it.asInt.toByte())};mask.clear()
        val nx=direct(4*count);r.getAsJsonArray("next").forEach{nx.putInt(it.asInt)};nx.clear()
        val mix=direct(8192*4);val neural=direct(8192*4);val gate=direct(4)
        check(NativeHybrid.reader(reader.weights,reader.spans,emb,floats(array(r["h"])),floats(array(r["mat"])),floats(array(r["reps"])),floats(array(r["features"])),mask,nx,count,mix,neural,gate)==0)
        val error=maxError(readFloats(mix),array(r["mixed"]));check(error<0.0001f)
        check(abs(gate.getFloat(0)-r["gate"].asFloat)<0.0001f)
        results.addProperty(name,error)
    }
    val tokens=snap.tokenizer.encode("The old knight").ids.take(2)
    check(tokens==ref.getAsJsonArray("tokens").map{it.asInt})
    val g=snap.grammar(JsonParser.parseString("""{"seed":1958,"bag":["the","old","knight","carries","the","lantern"],"labels":{"Sn":[{"id":1,"word":"knight"},{"id":2,"word":"lantern"}],"F":{"id":1,"word":"carries","actor":1,"object":2},"Mn":[{"id":1,"word":"old","x":1,"target":"entity"}],"Fr":false}}""").asJsonObject)
    check(g["matches"].asInt==5)
    results.addProperty("tokenizerMatch",true);results.addProperty("grammarMatches",5)
    results.addProperty("scope","Actual full snapshot CPU JNI numerical parity; short fixture only; Android device not run.")
    File(root,"kotlin-snapshot-parity.json").writeText(GsonBuilder().setPrettyPrinting().create().toJson(results)+"\n")
    println(results)
}
