# BARD HYBRID 20: native Android integration
Research snapshot, not a production model or prose-quality promotion.
The exact FP32 training checkpoints remain on the RAID. Transfer the native package only.
- `jniLibs/arm64-v8a/libbardhybrid.so` goes under Android app/src/bardLab/jniLibs/arm64-v8a (or corresponding isolated test flavor).
- Copy Kotlin sources from `src/kotlin` into an isolated project module. They use Gson and direct ByteBuffers.
- Copy `tensors/`, manifest.json, native-layout.json and tokenizer.json into a user-authorized app-private directory on the target. Do NOT pack 1.9 GiB into ordinary APK assets or embed tensor bytes inside Zig source.
- Open HybridSnapshot(directory), then use HybridScenePipeline for one controlled resolved scene, or use the portable C ABI documented in src/bard_hybrid.h. Game input carries three canonical beat/graph/grammar segments, authoritative actor/predicate/object and descriptor candidates. Scene state is not written by Bard.
- `bard_hybrid.zig` is the single native root. `build_native.sh` compiles host and ARM64 libraries. Kotlin contains transport/tokenizer/orchestration; neural operations, grammar and evidence math are Zig. No Python/PyTorch at runtime.
- Test in Bard Lab, not the user's production app or saves. Arm64 actual-device install, memory, speed, and quality not yet verified.
- Prior source reference: two 502,089,985 parameter 80-layer trunks; FP16 mapped assets and FP32 accumulation. Distinct trained bridge, writer, N, selector, tri-state, reader. Only the old 11-column reader schema has trained weights; 35 typed and 16 dynamic features advisory; no forced grammar copy or handcrafted stylistic ranking.
- Final host numerical reference: max next-token logit error 0.00027179718, argmax match 4/4.
- Controlled native Kotlin scene: 'The young prince holds the sword.'; N 6, descriptor mask 4, candidates 1; see full evidence, no claim of broad prose quality.
- 20-pass training overfit literary samples. No automatic promotion.
