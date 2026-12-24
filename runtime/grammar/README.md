# Bard standalone mathematical sentence compiler (Zig 0.16.0)

Independent of Bard neural inference. Original research implementation of the directional typed composition fragment, with an independent cut-free Lambek verifier from §8 of Joachim Lambek, [The Mathematics of Sentence Structure (1958)](https://doi.org/10.1080/00029890.1958.11989160). In the CCG component, X\Y consumes Y on the left and produces X; in the Lambek paper notation this is Y\X. The separately implemented verifier uses the paper's notation and proof rules: identity, left/right division introduction and elimination, product left/right, nonempty antecedents, no cut, exchange, contraction or weakening. Search is bounded; unknown or resource limit is abstention. CCG feature unification (person/number/case) and optional harmonic composition are a distinct extension; the independent Lambek check projects feature-bearing lexical types to basic atoms, not a claim that the paper formalizes these English features. **Not a complete English grammar or a proof of literary quality.**

## Build and run (server)

From the repository root:

```bash
zig test experiments/english_calculus/zig/compiler.zig -O ReleaseSafe
zig test experiments/english_calculus/zig/lambek.zig -O ReleaseSafe
zig build-exe experiments/english_calculus/zig/compiler.zig -O ReleaseSafe -femit-bin=sentence-compiler
./sentence-compiler --seed 1958 --paragraphs 5 --sentences 4 --min-words 3 --max-words 9 --proofs --lambek
```

Optional `--thesaurus` seeds a paragraph's shared lexical pool with one random related-term group. The default uses a purely random pool. Scores are pseudo-random, all words in the chosen pool are available at every position, and the bounded chart selects a type-licensed derivation of the requested word length. No fixed subject/verb/object slots or pregenerated sentences. Each generated sentence is paired with a CCG proof with type and rule details; `--lambek` additionally checks the ordered bare-type sequent using the direct proof search. Same seed produces repeatable output. No neural weights, Python runtime or network service is involved in the Zig executable.

The static lexicon is an original experimental typed annotation over 184 source-verified lemma/POS associations, with explicitly authored inflectional paradigms. It contains 402 surface forms after excluding five function words outside the safe narrow experiment and 916 typed entries. `lexicon-evidence.json` records dictionary sources, exact offsets and SHA-256. `thesaurus-groups.json` links related word lists to exact public-domain Fernald dictionary entries (PG28900); related terms are not automatically interchangeable. These source bodies are the pre-existing exact offline mirrors of the language corpus imported to ArcadeDB, not live database queries. The isolated corpus database is not currently listening on its known port, so this compiler deliberately avoids restarting it or placing load on the database. A read-only ArcadeDB source provider is a later integration point.

Natural language may be perfectly legitimate while outside this restricted grammar. The default random compiler is intended as an experiment: nonsense and repetitions are preserved, not silently polished. Do not use it as a broad validator or game storyteller.

Files:
- `calculus.zig`: typed directional composition and feature unification
- `lambek.zig`: separate direct cut-free verifier
- `compiler.zig`: weighted proof search, random word lattice, CLI
- `compiler_v1.zig`, `compiler_v2.zig`: preserved previous CLI revisions
- `lexicon.tsv`, `lexicon-evidence.json`: static typed word records and source provenance
- `thesaurus-groups.tsv`, `thesaurus-groups.json`: small random related-word source bank

## Same-word five-formalism comparison

```bash
zig test experiments/english_calculus/zig/five_formalisms.zig -O ReleaseSafe
zig build-exe experiments/english_calculus/zig/five_formalisms.zig -O ReleaseSafe -femit-bin=five-formalisms
./five-formalisms --seed 1958 --json the old knight carries the lantern
```

Functions lambek, categorial, hpsg, xtag, realization return independent restricted derivations/realizations. They share a lexical occurrence bag; output must use all occurrences exactly once. No requested arbitrary variation is forced, so repeats/abstentions are legitimate. The direct Lambek solver grounds lexical features, uses signed atom balance only as a negative prefilter and always seeks a cut-free ordered proof. Other modes are independently implemented restricted versions, not imports of full HPSG, XTAG or SimpleNLG. The observer script logs 100 native executions without generating any words. Confidence is relative vote count across 500 attempts (descriptive only); literal role audit is separate. Initial and optimized experiment outputs preserved in RAID five-formalism-compiler-v2 and v3.

### Explicit scene labels: Sn, Mnx, Fr (pilot)
`labeled_formalisms.zig` is a separate native CLI around the existing five
unchanged grammar functions. Sn is a registry of numbered referents, with
stable IDs even when a mutation switches their grammatical roles. A function F
binds actor and optional object IDs to a surface predicate. Mn lists numbered
modifiers and the x directive identifies their target S ID. Fr explicitly swaps
the two arguments for a transitive function; it does not move modifiers between
entities. See the exact JSON example in `labeled_formalisms.zig` tests.
Unbound or ambiguous IDs are rejected rather than guessed. Extra referents may
be held in context but are not emitted by the current single-clause fragment.

The initial label gate audits the grammar outputs (it does not change the
grammar algorithms or rerank their seeds). It reports wrong roles, wrong
modifier attachment, unsupported structure, or match; grammatical derivation
and label fit are orthogonal. Fr does not endow an object with magical abilities:
an independent world-state validator must authorize that event. The score is
an observed label-match rate, not a calibrated probability of prose quality.
Next: guide each independent search with these labels, support multiple
function instances, and add graph-based world feasibility, keeping the
unconstrained baseline for comparison.

### Label-directed native v2 (bounded)
`directed_formalisms.zig` enumerates unique input-word orders, applies the
common explicit Sn/Mnx/Fr binding constraint *before* any structural proof
search, and gives each of the five cited independent ordered derivation
functions its own seeded order of the compatible proposals. Lambek actually
proves a grounded ordered sequent; CCG charts the exact order; HPSG discharges
lexical complement features; XTAG reconstructs and verifies tree yield;
SimpleNLG-style realization builds and linearizes independent NP/VP phrase
plans. The synthetic label check alone cannot authorize invalid agreement.
All original unlabelled and label-audit binaries remain unmodified. If no
compatible derivation is found, return non-derivation/abstention; do not
return an unrequested role reversal or modifier attachment. This can
intentionally narrow surface diversity, and label matching is NOT game-world
feasibility. Single-clause, 8-word limit, distinct semantic referents.

### Action-bound lexical adverbs (v4)
`action_formalisms.zig` adds nine exact Chambers PD adverb subentries
(`action-lexical-evidence.json`) with locally assigned finite VP/VP and
VP\VP types (CCG argument-rightmost notation; same agreement variable on
both sides). The new `action_labels.zig` explicitly identifies modifier
namespace `target=entity|function`, x=entity ID or F1 ID. Stable noun
attachment survives argument reversal, and action attachment remains F1.
Manner adverbs may occur contiguous before a finite verb or after its
complete VP. No medial adverb between transitive verb and object, no
arbitrary scope/negation or multi-clause action handling yet. Actual Lambek
sequent and CCG chart consume the adverb's typed category. HPSG discharges
complements and independently checks lexical MOD placement; XTAG wraps
the derived VP tree and verifies full yield; SimpleNLG-style realizes a
core phrase specification plus pre/post VP adjunct slots. The existing
soft adjective ordering remains active, only within noun modifiers.
All five tied to shared approved word/role inputs, not shared proof.

### Current active compiler policy — user correction 2026-12-24 16:15 EST
The active `action_formalisms.zig` is grammar-only. Removed the handwritten
adjective-ranking function, priority sort, and style-cost output. It performs
only explicit role/attachment constraints, unique word-order exploration and
five independently justified grammar derivations. It does not choose a
preferred adjective order, narrative voice, or literary style. Those are
neural modeling tasks. The authored adjective preference experiment and old
action+style source/binaries remain archived on the RAID for reproducibility;
neither style module is imported in the active source. No learned prose gain
can be attributed to a grammar-constrained output alone. Existing experiments
are immutable historical baselines, not production settings.
