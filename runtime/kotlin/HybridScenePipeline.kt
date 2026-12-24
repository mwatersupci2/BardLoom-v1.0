package com.everweave.app.bard

import com.google.gson.*
import java.nio.ByteBuffer

/**
 * Research turn adapter. The game's engine supplies resolved facts and its
 * canonical serialized beat/graph/grammar mat. This does not change world truth.
 * Kotlin marshals the packets; neural computation is native Zig. The selector
 * is currently trained only for three optional descriptor choices. No claim
 * of unrestricted role/lexical discovery or full scene quality.
 */
class HybridScenePipeline(private val snap:HybridSnapshot) {
    data class Input(val segments:List<String>,val prosePrompt:String,val actor:String,
        val predicate:String,val objectName:String?,val descriptors:List<String>,
        val priorities:FloatArray,val mat:FloatArray=floatArrayOf(0f,0f))
    data class Output(val text:String,val n:Int,val selectedCount:Int,val descriptorMask:Int,
        val grammarCandidates:Int,val gateTrace:List<Float>,val reverseLatents:List<FloatArray>,val triStateLogits:List<FloatArray>,val obligationTrace:List<List<FloatArray>>,
        val unsupported:Boolean)
    private val game=snap.module("GAME");private val prose=snap.module("PROSE")
    private val writer=snap.module("WRITER_ADAPTER");private val cross=snap.module("BRIDGE_FORWARD")
    private val reverse=snap.module("BRIDGE_REVERSE");private val kind=snap.module("BRIDGE_KIND")
    private val length=snap.module("N_HEAD");private val selector=snap.module("NEURAL_SELECTOR")
    private val reader=snap.module("READER_HYBRID20");private val decision=snap.module("TRI_STATE")
    private val tokenizer=snap.tokenizer
    private val eos=tokenizer.specials.getValue("<eos>")
    private val forbidden=tokenizer.specials.values.filter{it!=eos}.toSet()
    private fun ids(s:String)=tokenizer.encode(s).ids
    private fun concat(v:List<FloatArray>):FloatArray{
        val out=FloatArray(v.sumOf{it.size});var i=0
        v.forEach{it.copyInto(out,i);i+=it.size};return out
    }
    private fun ints(v:IntArray)=direct(v.size*4).apply{asIntBuffer().put(v)}
    private fun mean(rows:List<FloatArray>):FloatArray{
        val out=direct(768*4)
        check(NativeHybrid.meanRows(floats(concat(rows)),rows.size,768,out)==0)
        return readFloats(out)
    }
    private fun representation(ids:IntArray):FloatArray{
        val out=direct(1536*4)
        check(NativeHybrid.candidateRepr(prose.embedding(),ints(ids),ids.size,out)==0)
        return readFloats(out)
    }
    private fun kindMemory(rows:List<FloatArray>,types:IntArray):FloatArray{
        val out=direct(rows.size*768*4)
        check(NativeHybrid.kindAdd(kind.weights,floats(concat(rows)),ints(types),rows.size,out)==0)
        return readFloats(out)
    }
    private fun argmax(x:FloatArray)=x.indices.maxBy{x[it]}
    private fun selectLogits(x:FloatArray):Int=x.indices.filter{it !in forbidden}.maxBy{x[it]}
    private fun encodeSegment(s:String):List<FloatArray>{
        val input=ids("<fantasy><facts>"+s+"\n<scene>")
        require(input.isNotEmpty())
        val ses=game.session(input.size)
        val rows=input.map{ses.step(it).hidden}
        val chunk=maxOf(1,(rows.size+3)/4)
        return rows.chunked(chunk).map(::mean)
    }
    private val methods=listOf("Lambek (1958)","CCG","HPSG-inspired","XTAG-inspired","SimpleNLG-style realization")
    private data class Candidate(val text:String,val tokens:IntArray,val features:FloatArray,val rep:FloatArray,val typed:FloatArray,val slots:ByteBuffer,val slotN:Int)
    private fun candidates(bag:List<String>,labels:JsonObject):List<Candidate>{
        val groups=linkedMapOf<String,IntArray>()
        for(seed in 1958..1961){
            val packet=JsonObject().apply{addProperty("seed",seed);add("bag",JsonArray().apply{bag.forEach{add(it)}});add("labels",labels)}
            val result=try{snap.grammar(packet)}catch(_:IllegalArgumentException){continue}
            for(e in result.getAsJsonArray("results")){
                val r=e.asJsonObject
                if(r["state"].asString!="derived" || r["verdict"].asString!="match")continue
                val words=r.getAsJsonArray("words").map{it.asString}
                require(words.groupingBy{it}.eachCount()==bag.groupingBy{it}.eachCount())
                val text=words.joinToString(" ").replaceFirstChar{it.uppercaseChar()}+"."
                val method=methods.indexOf(r["method"].asString);require(method>=0)
                groups.getOrPut(text){IntArray(5)}[method]++
            }
        }
        return groups.map{(text,counts)->
            val features=FloatArray(11)
            for(i in counts.indices)features[i]=counts[i]/4f
            features[5]=counts.sum()/20f;features[6]=1f // observed "match" binding
            val tokenIds=ids(text)+eos
            val typed=direct(35*4);check(NativeHybrid.typedSearch(ints(counts),4,0,typed)==0)
            val wordSlots=text.removeSuffix(".").lowercase().split(" ")
            val actor=labels.getAsJsonArray("Sn")[0].asJsonObject["word"].asString
            val obj=labels.getAsJsonArray("Sn").let{if(it.size()>1)it[1].asJsonObject["word"].asString else null}
            val f=labels.getAsJsonObject("F")["word"].asString
            val modifiers=labels.getAsJsonArray("Mn").map{it.asJsonObject["word"].asString}.toSet()
            val slots=direct(wordSlots.size*12);var pos=0
            for(w in wordSlots){slots.putInt(pos);slots.putInt(pos+w.length);slots.putInt(when(w){actor->1;f->2;obj->3;in modifiers->4;else->0});pos+=w.length+1}
            slots.clear()
            Candidate(text,tokenIds,features,representation(tokenIds),readFloats(typed),slots,wordSlots.size)
        }
    }
    fun generate(input:Input,maxNewTokens:Int=24):Output{
        require(input.segments.size==3 && input.descriptors.size==3 && input.priorities.size==9 && input.mat.size==2)
        require(maxNewTokens in 1..128)
        val vectors=input.segments.map(::encodeSegment)
        val memory=vectors.flatten()
        val types=vectors.flatMapIndexed{i,v->List(v.size){i}}.toIntArray()
        val withKind=kindMemory(memory,types)
        val prompt=ids(input.prosePrompt);require(prompt.isNotEmpty())
        val p=prose.session(prompt.size+maxNewTokens)
        var raw:HybridSnapshot.Session.Output?=null
        for(t in prompt)raw=p.step(t)
        fun bridged(x:FloatArray)=cross.head(2,writer.head(1,x,outputSize=768),withKind,outputSize=768)
        var q=bridged(raw!!.preNorm)
        val nbuf=floats(length.head(3,q,concat(vectors[0]),outputSize=4))
        check(NativeHybrid.softmax(nbuf,4)==0)
        val probs=readFloats(nbuf)
        val n=argmax(probs)+(if(input.objectName==null)3 else 5)
        val lexical=concat(input.descriptors.map{representation(ids(it)).copyOfRange(0,768)})
        val mask=argmax(selector.head(4,q,lexical,input.priorities,probs,8))
        val mods=input.descriptors.filterIndexed{i,_->mask and (1 shl i)!=0}
        val bag= mutableListOf("the").apply{addAll(mods);add(input.actor);add(input.predicate);input.objectName?.let{add("the");add(it)}}
        val labels=JsonObject().apply{
            add("Sn",JsonArray().apply{
                add(JsonObject().apply{addProperty("id",1);addProperty("word",input.actor)})
                input.objectName?.let{obj->add(JsonObject().apply{addProperty("id",2);addProperty("word",obj)})}
            })
            add("F",JsonObject().apply{addProperty("id",1);addProperty("word",input.predicate);addProperty("actor",1);input.objectName?.let{addProperty("object",2)}})
            add("Mn",JsonArray().apply{mods.forEachIndexed{i,m->add(JsonObject().apply{addProperty("id",i+1);addProperty("word",m);addProperty("x",1);addProperty("target","entity")})}})
            addProperty("Fr",false)
        }
        val bank=candidates(bag,labels)
        val reps=if(bank.isEmpty())direct(4) else floats(concat(bank.map{it.rep}));val feats=if(bank.isEmpty())direct(4) else floats(concat(bank.map{it.features}))
        // If the grammar abstains, the neural channel still produces its own
        // distribution. No forcing length or replacing a neural output.
        val emitted=ArrayList<Int>();val gateTrace=ArrayList<Float>();val drafts=ArrayList<FloatArray>()
        // Newly typed classifier is advisory. It is not silently wired into the
        // 11-feature reader that was trained before the new schema.
        val tri=bank.map{decision.head(5,p.finalizeHidden(q).hidden,it.rep,it.typed,outputSize=3)}
        val trace=ArrayList<List<FloatArray>>()
        fun obligations(eosState:Int):List<FloatArray>{
            val decoded=tokenizer.decode(emitted.toIntArray()).toByteArray(Charsets.UTF_8)
            val db=direct(maxOf(1,decoded.size)).apply{put(decoded);clear()}
            return bank.map{c->
                val body=c.text.toByteArray(Charsets.UTF_8);val tb=direct(body.size).apply{put(body);clear()}
                val next=eosState==0 && emitted.size<c.tokens.size && emitted.indices.all{emitted[it]==c.tokens[it]}
                val out=direct(16*4)
                check(NativeHybrid.obligations(tb,body.size,db,decoded.size,eosState,if(next)1 else 0,c.slots,c.slotN,out)>=0)
                readFloats(out)
            }
        }
        repeat(maxNewTokens){
            val h=p.finalizeHidden(q).hidden
            trace.add(obligations(0))
            val valid=direct(maxOf(bank.size,1));val next=direct(maxOf(bank.size,1)*4)
            for((i,c) in bank.withIndex()){
                val ok=emitted.size<c.tokens.size && emitted.indices.all{emitted[it]==c.tokens[it]}
                valid.put(i,if(ok)1.toByte() else 0.toByte());next.putInt(i*4,if(ok)c.tokens[emitted.size] else 0)
            }
            val mix=direct(8192*4);val neural=direct(8192*4);val gate=direct(4)
            check(NativeHybrid.reader(reader.weights,reader.spans,prose.embedding(),floats(h),floats(input.mat),reps,feats,valid,next,bank.size,mix,neural,gate)==0)
            gateTrace.add(gate.getFloat(0));val t=selectLogits(readFloats(mix))
            if(t==eos){trace.add(obligations(1));return finish(input,n,mods,mask,bank,emitted,gateTrace,memory,types,drafts,tri,trace)}
            emitted.add(t)
            q=bridged(p.step(t).preNorm)
            // Reverse bridge sees only accepted emitted text, not a speculative
            // next token or prompt state.
            drafts.add(p.finalizeHidden(q).hidden)
            if(tokenizer.decode(emitted.toIntArray()).endsWith(".")){trace.add(obligations(0));return finish(input,n,mods,mask,bank,emitted,gateTrace,memory,types,drafts,tri,trace)}
        }
        return finish(input,n,mods,mask,bank,emitted,gateTrace,memory,types,drafts,tri,trace)
    }
    private fun finish(input:Input,n:Int,mods:List<String>,mask:Int,bank:List<Candidate>,emitted:List<Int>,gate:List<Float>,memory:List<FloatArray>,types:IntArray,drafts:List<FloatArray>,tri:List<FloatArray>,trace:List<List<FloatArray>>):Output{
        val typed=kindMemory(memory,types)
        val d=concat(drafts)
        val review=if(drafts.isEmpty())emptyList() else memory.indices.map{i->reverse.head(2,typed.copyOfRange(i*768,(i+1)*768),d,outputSize=768)}
        return Output(tokenizer.decode(emitted.toIntArray()),n,mods.size,mask,bank.size,gate,review,tri,trace,bank.isEmpty())
    }
}
