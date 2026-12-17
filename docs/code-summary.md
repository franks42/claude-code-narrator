# Code summary: listening to a Clojure file

Status: idea, not started. Captured 2026-12-16.

## Goal

Make a code file or fragment comprehensible by ear. Reading code verbatim
does not work (parentheses, nesting, symbols), so speak a **summary and
outline** first, and let the listener drill into a form from there.

## What the listener wants to know

For a file or namespace, in this order:

1. File name and namespace.
2. Summary of the functionality the namespace implements.
3. Number of top-level forms.
4. For each top-level form: its type (`defn`, `defmacro`, `def`, `defmulti`,
   `defprotocol`, `defrecord`, …), the name it defines, arguments, and a
   one-line docstring summary.
5. Whether each function is pure or has side effects.
6. Dependencies and dependents, **local ones first**: which forms in this
   namespace a form calls and which call it. Local dependencies show how the
   namespace's functionality is built up.
7. External dependencies: required namespaces and libraries.

## Building blocks

- **clj-kondo analysis** (`--config '{:analysis true :output {:format :edn}}'`)
  gives namespace definitions, var definitions (kind, arglists, docstring,
  private), namespace usages and var usages. Local dependencies and dependents
  fall out of var usages within the same namespace; no model needed.
- **Purity heuristic**, deterministic:
  - names ending in `!`; `swap!`, `reset!`, `vswap!`, atoms, volatiles, agents
  - I/O: `println`, `prn`, `slurp`, `spit`, `clojure.java.io`, logging
  - Java interop calls and `set!`
  - transitively: calls to functions already found impure
  - report as "pure", "impure (why)", or "unknown"
- **Summary of the namespace**: the only part that needs a model (Claude),
  given the outline plus the source. Everything else stays fast, exact and
  offline.
- **Speech**: emit the outline as paragraphs and feed it to `read-file.py`'s
  reader, so pause and continue work, one paragraph per top-level form.
- **Speaking forms** (later, for drill-down): speak meaning rather than
  brackets: `->` as "take x, then …", `if` as "if … then … otherwise",
  comparisons infix, keywords without the colon; read two or three levels deep,
  then collapse ("a call to map over facts"). Use a different voice for
  docstrings and comments.

## Prior art

- Emacspeak (T. V. Raman): voice-lock (a different voice per syntax class),
  audio indentation, structural navigation.
  <https://emacspeak.sourceforge.net/releases/raman/publications/bc-emacspeak/publish-emacspeak-bc.html>
- StructJumper (CHI 2015): navigable syntax-tree outline for blind Java
  programmers. <https://catiembaker.github.io/StructJumper.pdf>
- CodeTalk (Microsoft, CHI 2018): glanceability and navigability by ear.
  <https://microsoft.com/en-us/research/uploads/prod/2018/04/CodeTalkCHI2018CameraReady.pdf>
- MathSpeak and ClearSpeak: bracketing nested expressions in speech, and its
  memory cost. <https://learn.microsoft.com/en-us/archive/blogs/murrays/speaking-subscripts-superscripts-and-fractions>
- CAITLIN: pitch per nesting level stops working after 5 or 6 levels.
  <https://arxiv.org/pdf/1311.4349>
- Blind programmers read method signatures first.
  <https://computer.org/csdl/journal/ts/2018/08/07987041/13rRUxjQyqR>

## Open questions

- Where does it live: in narrator (`/narrator:outline <file>`), or as a
  separate tool (babashka) that narrator calls?
- Babashka plus clj-kondo as dependencies, or the clj-kondo binary only?
- Fragments (not whole files): analyze a selection or clipboard text, or
  only whole namespaces?
- How much of the outline to speak by default before drilling in, for
  namespaces with many forms?
- Languages beyond Clojure later (tree-sitter), or Clojure only?

## Decisions

- 2026-12-16: summary and outline first, verbatim reading later or never —
  reading Lisp verbatim is not comprehensible by ear.
- 2026-12-16: deferred; a project of its own.
