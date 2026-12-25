# Testing and verification

A renderer that guesses has an unusual way to fail: it can look perfectly fine
while showing you the wrong thing. This document explains how Manday guards
against that, and what remains unproved. See [Architecture](architecture.md) for
the design itself.

Run everything with:

```bash
make check lint test
```

## The strategy

Each risk is met with the strongest tool that suits it, starting with the
compiler.

```mermaid
flowchart TD
    bug(["🐛 A bug sets out"])
    bug --> types{"🧱 Refinement types<br/>and effects"}
    types -- "still going" --> props{"🎲 Property tests"}
    props -- "still going" --> model{"♟️ Model checking"}
    model -- "still going" --> conform{"🪞 Conformance"}
    conform -- "still going" --> sched{"🧵 Schedule<br/>exploration"}
    sched -- "still going" --> eyes{"👀 Driving<br/>the real window"}

    types -- "impossible value,<br/>hidden side effect" --> squash["💥 Squashed"]
    props -- "wrong arithmetic" --> squash
    model -- "wrong protocol" --> squash
    conform -- "right protocol,<br/>wrong code" --> squash
    sched -- "unlucky timing" --> squash
    eyes -- "wrong picture" --> squash
```

| Question                                        | Answered by               |
| ----------------------------------------------- | ------------------------- |
| Can a view leave the range that `f64` resolves? | Refinement types          |
| Is the arithmetic right for any input?          | Property tests            |
| Is the fast kernel the same as the clear one?   | Property tests, an oracle |
| Can the window lie about what is real?          | Model checking            |
| Can threads and channels break the protocol?    | Schedule exploration      |
| Does the code do what the model says?           | Conformance               |
| Would the checks notice if we got it wrong?     | Mutants                   |
| Does it look right and feel quick?              | A person, so far          |

## Refinement types and effects

`viewport` defines `Span`, `Coord`, `Dim`, `Limit` and `Rung`, and `session`
defines `Step`. Where the compiler can prove that a value fits, it does.
Elsewhere, code has to choose: `T(x)` traps on a bad value, and `T.check(x)`
returns an `Option`. The `*_near` functions turn anything at all, NaN included,
into the nearest legal value.

Effects make the tests simple. No mocks are involved: a test provides a fixed
clock, deterministic tasks or the scalar kernel in place of the real service.

## Property tests

These state a rule and try it on hundreds or thousands of generated cases. A
failure is shrunk to a small example.

- **The kernel** matches a scalar one, written for clarity, bit for bit. The set
  is symmetric, escapes do not depend on the limit, and the shortcut for the
  main cardioid and disc never hides an escape.
- **The view** keeps the point under the pointer still while zooming, survives
  raw 64-bit patterns as input, and returns to the same view after climbing the
  zoom ladder and coming back down.
- **Every stage** samples the whole window, whatever its size.

Ordinary tests cover claims with an exact answer. The most telling are that
every wheel notch, zoom key and screen move tested lands on a scene in the plan,
and that a drag over stored neighbours gives the same colours as a fresh render.

Generated cases come from fixed seeds, so a run is repeatable. A failure prints
its seed, a replay token and the command to run it again.

## Model checking

The protocol decides when pixels may be called real. Its bugs would hide in
orderings: input arriving between the last row and the result, say. Testing a
few is luck. The model in `session_model_tests.blood` visits every one, for up
to three inputs.

```mermaid
stateDiagram-v2
    state "🔮 Guess" as Guess
    state "🌫️ Coarse" as Coarse
    state "💎 Sharp" as Sharp

    [*] --> Guess
    Guess --> Coarse: a coarse stage lands
    Guess --> Sharp: a full stage lands
    Coarse --> Sharp: finer stages land
    Coarse --> Guess: input
    Sharp --> Guess: input
    Sharp --> Sharp: recall
    Guess --> Sharp: recall
    Coarse --> Sharp: recall
```

That is what the window shows; a *recall* is input that asks for a stored view.
The model combines it with the job in flight
(painting or landed, current or outdated, whole or torn, for the window or ahead
of input) and with what the store holds. It establishes that:

- **Nothing false is shown (safety).** Pixels presented as real are whole, and
  belong to the current view.
- **Nothing false is stored (safety).** No half-finished picture gets into the
  store, where it could surface later.
- **You get your picture (liveness).** Once input stops, the window becomes
  sharp and stays so, provided that the worker and the loop keep running.

## Conformance and mutants

A proof about a model says nothing about the code until the two are tied
together. The conformance test drives the real `Session` along every edge of the
model and compares the state after each step.

The checks are checked too. Each mutant below breaks one rule on purpose, and
the suite fails unless the checker objects.

```mermaid
flowchart LR
    m1["👹 Ignore the generation"] --> c1["🚨 stale pixels on screen"]
    m2["👺 Show work done ahead"] --> c2["🚨 another view on screen"]
    m3["👻 Accept torn pictures"] --> c3["🚨 a torn picture in the store"]
    m4["🧟 Never free the worker"] --> c4["🚨 never becomes sharp"]
```

## Schedule exploration

The model assumes that jobs and results arrive as sent. The tests in
`desk_tests.blood` drop that assumption: they run `desk`, the worker, the
renderer and the channels together, on windows of a pixel or two.

`make test` runs each once, on real threads. With
[Bloom](https://github.com/leynos/bloom), a patched Blood, they run under many
schedules, chosen so that nothing depends on luck:

```bash
make schedules BLOOM=/path/to/bloom/bin/bloom
```

| Claim                                         | Explored                |
| --------------------------------------------- | ----------------------- |
| A render that calls itself complete is whole  | Every schedule          |
| Closing the window always lets the worker go  | At most two preemptions |
| Input never leaves a stale or torn picture up | At most two preemptions |
| Input never puts a torn picture in the store  | At most two preemptions |

A *preemption* takes the processor from a task that could have carried on. Most
timing bugs need only one or two. The target allows one unless told otherwise,
which takes seconds. For two, as in the table, pass `PREEMPTIONS=2` and wait
about five minutes.

## What is not proved

- **Every timing.** Apart from the renderer's, a bug that needs three or more
  preemptions could remain. Exploration uses two rows and two render workers.
- **Weak memory.** Exploration assumes sequentially consistent memory. It finds
  an ordering that is too weak only where that leaves raw memory unprotected.
- **The channels themselves.** Native code gives a one-item channel a lock-free
  ring. Under exploration it is a queue behind a mutex, so what is tested is how
  Manday uses its channels, not the ring.
- **More than three inputs.** The model stops there. The protocol keeps no
  history beyond the current generation, so more should add nothing new, but
  that is an argument and not a proof.
- **The main loop.** Its protocol is in `desk` and is tested, but the rest of
  `main.blood`, which deals with the window and frame timing, is not.
- **The window.** It has been driven by hand-written scripts on a virtual
  display with a software renderer, and the screenshots inspected by eye. These
  scripts are not in the repository.
- **Speed.** Nothing fails if rendering becomes slower.
- **Continuous integration.** There is none yet, so the checks run only when
  somebody runs them.

## Adding to it

- New arithmetic: write a property, and prefer a rule to a list of examples.
- New kernel: test it against the scalar oracle.
- New protocol step: extend the model first, then `Session`, then the
  conformance test, and add a mutant that breaks the new rule.
- New channel or atomic: add a scenario to `desk_tests.blood`, and run
  `make schedules`.
