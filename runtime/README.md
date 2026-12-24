# BARD HYBRID 20 — immutable experimental Android handoff

Freeze the two complete 20-pass branches (ordinary mixture and calibrated copy reader);
the named candidate is the calibrated pass 20, with control retained. Neither is a
production promotion. Both unchanged 502M GAME and PROSE trunks, actual SceneBridge,
WriterAdapter, N head, conditioned selector, typed decision head and compiler-reader
checkpoints remain distinct. The old readout is preserved; the new typed/frontier
packet was tested separately, not trained into the 20-pass reader. Do not silently
combine incompatible experimental heads or claim production parity.

Deployment contract: Zig numerical runtime + grammar library, FP16 little-endian raw
tensor assets with metadata and source hashes; Kotlin loads assets by paths or
direct buffers. Do not bake gigabytes of tensors into Zig source or APK. Exact FP32
PyTorch originals stay on the RAID. Single Zig root can import mathematical modules;
the native ELF shared object, model assets and tokenizer are transferred together.
A small JNI adapter may only marshal data (no prose decisions). The model remains
research-only, engine canonical state read-only, no production app changes.

Validation ladder: (1) exact checkpoint IDs, 20-pass metrics and full outputs;
(2) raw export complete, per-tensor shape/offset and checksums; (3) portable Zig
grammar ABI matching existing proof records; (4) native backbone and learned heads
with actual GPU reference logits; (5) complete GAME/PROSE/BRIDGE/selector/grammar
round trip against Python reference; (6) Android arm64 JNI and separate Bard Lab
instrumentation, then actual device RAM, latency and scene output inspection.
Every incomplete or experimental feature is named in the manifest.
