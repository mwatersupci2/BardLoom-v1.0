# BardLoom v1.0

An experimental neuro-symbolic small language model with a native Zig inference engine.

First benchmark: **BARD HYBRID 20**. Python/PyTorch is for GPU training and research; Zig handles portable CPU inference, with C ABI and Kotlin/JNI for games. Separate GAME and PROSE networks (502M parameters each) communicate through a learned bidirectional bridge. Formal grammar provides evidence, never handwritten style preferences.

## Proprietary software and licensing

**BardLoom is proprietary. All rights reserved.** Public access to this repository or its releases does not constitute an open-source license or permission to use the project.

The proprietary source code, model weights, compiled binaries, SDK, and other project-owned materials are **not authorized for use, copying, reproduction, modification, distribution, resale, sublicensing, commercial deployment, or incorporation into another project without an express written license from the rights holder.** No license is granted by downloading or viewing these materials.

Third-party and public-domain materials retain their respective rights and terms. Nothing in this notice limits rights expressly granted by applicable law or GitHub's platform terms. For licensing inquiries, contact the repository owner.

## Disclaimer of warranties and limitation of liability

**BARDLOOM — EXPERIMENTAL SOFTWARE; AS IS; NO WARRANTY.**

As far as applicable law allows, BardLoom and its associated source code, binaries, model weights, SDK, documentation, and outputs (collectively, the "Materials") are furnished strictly **"AS IS," "AS AVAILABLE," and "WITH ALL FAULTS."** The copyright holders, authors, contributors, and their affiliates expressly disclaim warranties, representations, guarantees, and conditions, whether express, implied, or statutory. This includes implied warranties of merchantability, fitness for a particular purpose, title, and non-infringement, as well as any assurance of accuracy, security, reliability, quality, uninterrupted operation, or freedom from defects.

**TO THE FULLEST EXTENT PERMITTED BY LAW, NO COPYRIGHT HOLDER, AUTHOR, CONTRIBUTOR, AFFILIATE, OR REPRESENTATIVE SHALL BE LIABLE FOR CLAIMS, LOSSES, COSTS, OR DAMAGES OF ANY KIND RESULTING FROM OR CONNECTED WITH THE MATERIALS, WHETHER ARISING UNDER CONTRACT, TORT (INCLUDING NEGLIGENCE), STRICT LIABILITY, STATUTE, OR ANY OTHER LEGAL THEORY.** This exclusion extends to direct and indirect losses, incidental, special, consequential, exemplary, and punitive damages, lost revenue or profits, loss of data or use, lost business opportunities, interruption of operations, security incidents, third-party claims, and the cost of substitute goods or services. It applies regardless of whether the loss was foreseeable or the possibility of it had been brought to the rights holder's attention.

These disclaimers encompass downloading, installation, execution, reliance, failure to operate, integration, alteration, redistribution, and **unauthorized or unlicensed acquisition or use** of the Materials. Persons who obtain or use the Materials bear responsibility for their own actions, systems, data, compliance, and independent verification of outputs. The rights holder disclaims any duty to maintain, support, repair, update, or provide technical assistance. The Materials are not certified or intended for high-stakes or safety-critical applications.

Nothing in this notice purports to exclude or restrict liability that cannot lawfully be excluded or restricted, supersede non-waivable statutory rights, or override a binding written license agreement.

## Reservation of rights and unauthorized use

**NO LICENSE IS GRANTED**, whether expressly, by implication, by estoppel, or otherwise, under any copyright, patent, trademark, or other proprietary right held by the rights holder, except as expressly authorized in a separate written agreement or permitted by applicable law or platform terms.

Unauthorized copying, modification, exploitation, or distribution does not establish an authorized relationship, confer ownership, or impose any support or service obligation on the rights holder. The rights holder reserves all claims, defenses, and remedies available under applicable law, including injunctive relief, damages, and recovery of permissible costs and fees. A delay or failure to exercise a right does not constitute a waiver of that right.

The BardLoom name, branding, and contributor names may not be used to imply affiliation, sponsorship, or endorsement without prior written permission. Independent third-party materials retain their own applicable terms.

Any authorized licensee must obtain a separate written license defining permitted uses and conditions. Contractual limitations, indemnification, and other obligations are governed by that agreement where applicable; this public notice is not a grant of rights or a substitute for such an agreement.

## Model weights and downloads

For authorized users and integrations only. The complete model weights are **not stored in Git history** because of their size. They are included in the benchmark release asset:

- [Download BARD HYBRID 20 native model archive (FP16 weights and runtime; 2,022,594,560 bytes)](https://github.com/mwatersupci2/BardLoom-v1.0/releases/download/v1.0-benchmark/BARD-HYBRID-20-native.tar)
- [Download Android Zig SDK (source and compiled ARM64 library, no weights)](https://github.com/mwatersupci2/BardLoom-v1.0/releases/download/v1.0-benchmark/BARD-HYBRID-20-Android-Zig-SDK.zip)

The TAR contains `BARD-HYBRID-20/tensors/GAME.bin`, `PROSE.bin`, `BRIDGE.bin`, `N_HEAD.bin`, `NEURAL_SELECTOR.bin`, `TRI_STATE.bin`, all three reader variants, and the writer-adapter weights. It also contains the model manifest, tokenizer and portable native runtime. Extract it using `tar -xf BARD-HYBRID-20-native.tar` and point the authorized integration at the extracted `BARD-HYBRID-20/` directory.

Archive SHA-256: `d1ef7b06eab7d0e32a71abb40bcafaab6afedfbcbae254b34afe9f953174b299` (matches the GitHub uploaded asset digest). Original training-format checkpoints are retained on the owner's server.

## Repository

- `runtime/`: Zig inference, cited grammar functions, native C ABI, Kotlin/JNI and tests.
- `benchmark/`: snapshot metadata and numerical results.
- `dist/`: compiled Android Zig integration SDK (weights supplied separately in the release).

Research benchmark, not a production release. The 20-pass experiment overfit independent prose; no production quality or commercial redistribution clearance is claimed. Android ARM64 cross-compilation and actual-weight desktop numerical validation are separate from phone performance. Original checkpoints and controls remain on the server. Commercial redistribution clearance is pending.
