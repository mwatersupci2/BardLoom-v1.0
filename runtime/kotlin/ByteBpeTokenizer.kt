package com.everweave.app.bard
import com.google.gson.*
import java.io.File
import java.nio.charset.StandardCharsets
import java.util.regex.Pattern
private fun read(f: File): JsonObject = JsonParser.parseString(f.readText()).asJsonObject
private fun JsonObject.i(k: String) = get(k).asInt
private fun JsonObject.s(k: String) = get(k).asString
private fun ints(x: JsonElement) = x.asJsonArray.map { it.asInt }.toIntArray()
private fun bools(x: JsonElement) = x.asJsonArray.map { it.asBoolean }.toBooleanArray()

data class Encoded(val ids: IntArray,val offsets: List<Pair<Int,Int>>,val mask: BooleanArray, val text:String)
class ByteBpeTokenizer private constructor(private val vocab:Map<String,Int>,private val rank:Map<Pair<String,String>,Int>,val specials:Map<String,Int>) {
    private val cpByByte = IntArray(256)
    private val inverse = HashMap<Int,Byte>()
    private val tokenById = vocab.entries.associate { (s,i) -> i to s }
    private val regex=Pattern.compile("'s|'t|'re|'ve|'m|'ll|'d| ?\\p{L}+| ?\\p{N}+| ?[^\\s\\p{L}\\p{N}]+|\\s+(?!\\S)|\\s+",Pattern.UNICODE_CHARACTER_CLASS)
    init {
        val plain=(33..126).toSet()+(161..172).toSet()+(174..255).toSet()
        var extra=256
        for (b in 0..255) { val cp=if(b in plain)b else extra++;cpByByte[b]=cp;inverse[cp]=b.toByte() }
    }
    companion object {
        fun load(f:File):ByteBpeTokenizer {
            val j=read(f);val m=j.getAsJsonObject("model");require(m.s("type")=="BPE")
            require(m.get("dropout").isJsonNull && !m.get("byte_fallback").asBoolean)
            require(j.get("normalizer").isJsonNull && j.get("post_processor").isJsonNull)
            val pre=j.getAsJsonObject("pre_tokenizer");require(pre.s("type")=="ByteLevel" && !pre.get("add_prefix_space").asBoolean && pre.get("use_regex").asBoolean)
            val vs=m.getAsJsonObject("vocab").entrySet().associate{it.key to it.value.asInt}
            val rs=m.getAsJsonArray("merges").mapIndexed{ix,e->val a=e.asJsonArray; (a[0].asString to a[1].asString) to ix}.toMap()
            val ss=j.getAsJsonArray("added_tokens").associate{e->val o=e.asJsonObject;require(o.get("special").asBoolean&&!o.get("lstrip").asBoolean&&!o.get("rstrip").asBoolean&&!o.get("single_word").asBoolean);o.s("content") to o.i("id")}
            return ByteBpeTokenizer(vs,rs,ss)
        }
    }
    private data class Sym(val value:String,val lo:Int,val hi:Int)
    private fun sub(text:String,out:MutableList<Int>,offsets:MutableList<Pair<Int,Int>>,start:Int,end:Int) {
        if(start==end)return
        val matcher=regex.matcher(text.substring(start,end))
        var previous=0
        while(matcher.find()){
            require(matcher.start()==previous){"unmatched byte pretokenizer segment"};previous=matcher.end()
            val a=start+matcher.start();val b=start+matcher.end()
            val syms=ArrayList<Sym>();var p=a
            while(p<b){val cp=text.codePointAt(p);val chars=Character.toChars(cp);val bytes=String(chars).toByteArray(StandardCharsets.UTF_8)
                val off=text.codePointCount(0,p)
                for(k in bytes) syms.add(Sym(String(Character.toChars(cpByByte[k.toInt() and 255])),off,off+1))
                p+=chars.size
            }
            while(syms.size>1){
                var pair:Pair<String,String>?=null;var best=Int.MAX_VALUE
                for(i in 0 until syms.lastIndex){val key=syms[i].value to syms[i+1].value;val r=rank[key]?:continue;if(r<best){best=r;pair=key}}
                if(pair==null)break
                val merged=ArrayList<Sym>();var i=0
                while(i<syms.size){
                    val a0=syms[i]
                    if(i+1<syms.size && (a0.value to syms[i+1].value)==pair){val b0=syms[i+1];merged.add(Sym(a0.value+b0.value,a0.lo,b0.hi));i+=2}
                    else {merged.add(a0);i++}
                }
                syms.clear();syms.addAll(merged)
            }
            for(s in syms){out.add(vocab[s.value]?:error("token missing ${s.value}"));offsets.add(s.lo to s.hi)}
        }
        require(previous==end-start){"tokenization did not cover text"}
    }
    fun encode(text:String,spans:List<Pair<Int,Int>> = emptyList()):Encoded {
        val ids=ArrayList<Int>();val offs=ArrayList<Pair<Int,Int>>();var p=0
        while(p<text.length){
            val next=specials.keys.mapNotNull { s->val i=text.indexOf(s,p);if(i<0)null else i to s }.minByOrNull{it.first}
            val end=next?.first?:text.length;sub(text,ids,offs,p,end)
            if(next==null)break
            val s=next.second;ids.add(specials.getValue(s));offs.add(text.codePointCount(0,end) to text.codePointCount(0,end+s.length));p=end+s.length
        }
        val m=BooleanArray(ids.size){i->val(a,b)=offs[i]; ids[i] !in specials.values && spans.any{(l,r)->l<=a&&a<b&&b<=r}}
        return Encoded(ids.toIntArray(),offs,m,text)
    }
    fun decode(ids:IntArray):String {
        val out=java.io.ByteArrayOutputStream()
        for(i in ids){
            if(i in specials.values)continue
            val s=tokenById[i]?:error("invalid token id")
            s.codePoints().forEach { cp->out.write((inverse[cp]?:error("unknown byte character")).toInt() and 255) }
        }
        return out.toString("UTF-8")
    }
    fun plain(prompt:String):Encoded = encode("<fantasy><facts>"+prompt+"\n<scene>")
    fun scene(card:JsonObject):Encoded {
        val keys=listOf("instruction","resolution","visible_setting","required_labels")
        require(card.keySet().toList()==keys && keys.all{card[it].isJsonPrimitive&&card[it].asJsonPrimitive.isString}){"invalid scene card"}
        val b=StringBuilder("<fantasy><facts>{");val spans=ArrayList<Pair<Int,Int>>()
        for((ix,k) in keys.withIndex()){
            val v=card.s(k).let{if(ix==0) it else " "+it.trimStart()}
            // Preserve Python canonical JSON ensure_ascii=False. Fail closed on escaped values as reference.
            require(v.none{it=='"' || it=='\\' || it.code<32}){"escaped JSON value: use tested plain-card encoding or fallback"}
            if(ix>0)b.append(", ");b.append('"').append(k).append("\": \"")
            val lo=b.codePointCount(0,b.length);b.append(v);val hi=b.codePointCount(0,b.length)
            if(ix>0)spans.add(lo to hi)
            b.append('"')
        }
        b.append("}\n<scene>")
        return encode(b.toString(),spans).also{require(it.mask.any{v->v})}
    }
}
