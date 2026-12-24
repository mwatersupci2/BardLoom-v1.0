# BardLoom v1.0

An experimental neuro-symbolic small language model with a native Zig inference engine.

First benchmark: **BARD HYBRID 20**. Python/PyTorch is for GPU training and research; Zig handles portable CPU inference, with C ABI and Kotlin/JNI for games. Separate GAME and PROSE networks (502M parameters each) communicate through a learned bidirectional bridge. Formal grammar provides evidence, never handwritten style preferences.

## Repository

- `runtime/`: Zig inference, cited grammar functions, native C ABI, Kotlin/JNI and tests.
- `benchmark/`: snapshot metadata and numerical results (added separately).

Research-only private development. The 20-pass experiment overfit independent prose; no production quality or commercial redistribution clearance is claimed. Android ARM64 cross-compilation and actual-weight desktop numerical validation are separate from phone performance. Original checkpoints and controls remain on the server. Keep private until the owner approves a release and reviews rights.
