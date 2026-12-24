package com.everweave.app.bard
import com.google.gson.*
import java.io.File
fun main(args:Array<String>){
    val root=File(args.single());val f=JsonParser.parseString(File(root,"scene-fixture.json").readText()).asJsonObject
    val snap=HybridSnapshot(root);val pipeline=HybridScenePipeline(snap)
    fun strings(key:String)=f.getAsJsonArray(key).map{it.asString}
    val input=HybridScenePipeline.Input(strings("segments"),f["prosePrompt"].asString,f["actor"].asString,f["predicate"].asString,
        f["objectName"].takeUnless{it.isJsonNull}?.asString,strings("descriptors"),f.getAsJsonArray("priorities").map{it.asFloat}.toFloatArray())
    val start=System.nanoTime()
    val result=pipeline.generate(input,24)
    val json=GsonBuilder().setPrettyPrinting().create().toJsonTree(result).asJsonObject
    json.addProperty("fixture",f["fixture_id"].asString);json.addProperty("expectedN",f["expectedN"].asInt);json.addProperty("expectedMask",f["expectedMask"].asInt)
    json.addProperty("elapsedSeconds",(System.nanoTime()-start)/1e9)
    json.addProperty("scope","Native CPU Kotlin host controlled resolved scene research test, not Android handset, no automatic promotion.")
    File(root,"kotlin-scene-test.json").writeText(GsonBuilder().setPrettyPrinting().create().toJson(json)+"\n")
    println("Scene: "+result.text+" N="+result.n+" mask="+result.descriptorMask+" candidates="+result.grammarCandidates+" seconds="+json["elapsedSeconds"])
}
