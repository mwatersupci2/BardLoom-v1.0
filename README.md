# BardLoom v1.0

An experimental neuro-symbolic small language model with a native Zig inference engine.

BardLoom's first benchmark snapshot is **BARD HYBRID 20**. Python/PyTorch is the research and GPU-training environment; the native Zig runtime performs CPU inference, exposed through a portable C ABI and Kotlin/JNI adapter. GAME and PROSE are separate 502M-parameter networks connected by a learned bidirectional bridge. Deterministic grammar provides structural evidence, not handwritten literary preference.

## Status

Research-only private development. The 20-pass experiment overfit independent prose; no production-quality claim or commercial redistribution clearance is made. Android ARM64 cross-compilation and short actual-weight desktop numerical validation are separate from real handset performance. The original weights, provenance, and experimental controls are preserved on the owner's server. Source and artifact verification will be added here.

Keep this repository private until the owner has reviewed the model and corpus rights and approved publication.
