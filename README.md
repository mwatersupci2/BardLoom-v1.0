# BardLoom v1.0

An experimental neuro-symbolic small language model with a native Zig inference engine.

First benchmark: **BARD HYBRID 20**. Python/PyTorch is for GPU training and research; Zig handles portable CPU inference, with C ABI and Kotlin/JNI for games. Separate GAME and PROSE networks (502M parameters each) communicate through a learned bidirectional bridge. Formal grammar provides evidence, never handwritten style preferences.

## Proprietary software and licensing

**BardLoom is proprietary. All rights reserved.** Public access to this repository or its releases does not constitute an open-source license or permission to use the project.

The proprietary source code, model weights, compiled binaries, SDK, and other project-owned materials are **not authorized for use, copying, reproduction, modification, distribution, resale, sublicensing, commercial deployment, or incorporation into another project without an express written license from the rights holder.** No license is granted by downloading or viewing these materials.

Third-party and public-domain materials retain their respective rights and terms. Nothing in this notice limits rights expressly granted by applicable law or GitHub's platform terms. For licensing inquiries, contact the repository owner.

## Repository

- `runtime/`: Zig inference, cited grammar functions, native C ABI, Kotlin/JNI and tests.
- `benchmark/`: snapshot metadata and numerical results.
- `dist/`: compiled Android Zig integration SDK (weights supplied separately in the release).

Research benchmark, not a production release. The 20-pass experiment overfit independent prose; no production quality or commercial redistribution clearance is claimed. Android ARM64 cross-compilation and actual-weight desktop numerical validation are separate from phone performance. Original checkpoints and controls remain on the server. Commercial redistribution clearance is pending.
