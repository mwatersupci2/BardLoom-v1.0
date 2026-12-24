# BardLoom v1.0

An experimental neuro-symbolic small language model with a native Zig inference engine.

First benchmark: **BARD HYBRID 20**. Python/PyTorch is for GPU training and research; Zig handles portable CPU inference, with C ABI and Kotlin/JNI for games. Separate GAME and PROSE networks (502M parameters each) communicate through a learned bidirectional bridge. Formal grammar provides evidence, never handwritten style preferences.

## Proprietary software and licensing

**BardLoom is proprietary. All rights reserved.** Public access to this repository or its releases does not constitute an open-source license or permission to use the project.

The proprietary source code, model weights, compiled binaries, SDK, and other project-owned materials are **not authorized for use, copying, reproduction, modification, distribution, resale, sublicensing, commercial deployment, or incorporation into another project without an express written license from the rights holder.** No license is granted by downloading or viewing these materials.

Third-party and public-domain materials retain their respective rights and terms. Nothing in this notice limits rights expressly granted by applicable law or GitHub's platform terms. For licensing inquiries, contact the repository owner.

## Disclaimer of warranties, assumption of risk, and limitation of liability

**EXPERIMENTAL SOFTWARE — NO WARRANTY — USE OR RELIANCE AT YOUR OWN RISK.**

BardLoom, its model weights, source code, compiled binaries, SDK, documentation, benchmark results, and generated outputs are made available **"AS IS," "AS AVAILABLE," and "WITH ALL FAULTS."** To the fullest extent permitted by applicable law, the rights holder, developers, contributors, affiliates, and representatives disclaim all express, implied, and statutory warranties, including warranties of merchantability, fitness for a particular purpose, title, non-infringement, accuracy, suitability, reliability, security, and uninterrupted or error-free operation. No guarantee is made concerning the accuracy, safety, legality, or fitness of model-generated content or results. No maintenance, support, updates, or defect correction is promised.

BardLoom is an experimental research model, not a certified or production-ready system. It must not be relied upon for medical, legal, financial, emergency, safety-critical, or other high-stakes decisions. Anyone who accesses, obtains, installs, executes, modifies, integrates, deploys, redistributes, or relies on the materials is responsible for independently evaluating them, safeguarding their own systems and data, verifying outputs, complying with applicable law and third-party rights, and obtaining any required permissions. Unauthorized use remains unauthorized; this warning grants no license.

**TO THE MAXIMUM EXTENT PERMITTED BY APPLICABLE LAW, THE RIGHTS HOLDER, DEVELOPERS, CONTRIBUTORS, AFFILIATES, AND REPRESENTATIVES SHALL NOT BE LIABLE FOR ANY CLAIM, LOSS, OR DAMAGE ARISING FROM OR RELATING TO THE MATERIALS, THEIR AVAILABILITY, THEIR USE OR INABILITY TO BE USED, THEIR MODIFICATION, THEIR DISTRIBUTION, OR RELIANCE ON THEIR OUTPUTS, INCLUDING UNAUTHORIZED OR UNLICENSED USE.** This limitation includes direct, indirect, incidental, special, consequential, exemplary, and punitive damages, loss of profits, revenue, business, data, goodwill, equipment, or opportunities, interruption of operations, security incidents, and third-party claims, regardless of the asserted theory of liability, including contract, tort (including negligence), or otherwise, even if advised of the possibility of such damages.

Nothing in this notice excludes or limits liability to the extent that exclusion or limitation is prohibited by applicable law, or overrides any non-waivable rights, third-party license, or binding written agreement.

## Reservation of rights and unauthorized use

The rights holder expressly reserves all available intellectual-property rights, claims, defenses, and remedies concerning unauthorized copying, use, distribution, commercialization, misrepresentation, or other infringement, including injunctive relief, damages, and recovery of costs and fees where allowed by law. Failure to enforce a right in one instance does not constitute a waiver of that or any other right. No endorsement, agency, partnership, affiliation, or permission to use the BardLoom name or branding is implied.

An unauthorized copy, fork, modification, derivative, or distribution does not create a license, transfer ownership, impose a support obligation, or establish an authorized relationship with the rights holder. Persons engaging in unauthorized conduct are responsible for their own conduct and for liabilities arising from it under applicable law. A separate written license agreement may establish binding contractual terms, indemnification obligations, permitted uses, and additional remedies; this public notice does not itself represent such an agreement.

## Repository

- `runtime/`: Zig inference, cited grammar functions, native C ABI, Kotlin/JNI and tests.
- `benchmark/`: snapshot metadata and numerical results.
- `dist/`: compiled Android Zig integration SDK (weights supplied separately in the release).

Research benchmark, not a production release. The 20-pass experiment overfit independent prose; no production quality or commercial redistribution clearance is claimed. Android ARM64 cross-compilation and actual-weight desktop numerical validation are separate from phone performance. Original checkpoints and controls remain on the server. Commercial redistribution clearance is pending.
