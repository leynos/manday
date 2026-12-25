# Architecture

Manday is one process with two characters in it. The *window* is an optimist: it
answers every input at once, with whatever pixels it has to hand. The *worker*
is a pedant: it computes the exact picture, and does not care how long you have
been waiting. Most of the design is about letting both be themselves.

For the reasons to believe that it works, see
[Testing and verification](testing-and-verification.md).

## The cast

The window loop owns all the state. The worker owns none: jobs go in, outcomes
come out, and one shared number tells it when to give up.

```mermaid
flowchart LR
    you(["🧑‍🚀 You"])

    subgraph optimist["🌞 Window loop: the optimist"]
        app["app<br/>input to view, drawing"]
        session["session<br/>who may show what"]
        ahead["ahead<br/>what you will do next"]
        store[("store<br/>finished pictures")]
    end

    subgraph pedant["🧐 Worker: the pedant"]
        render["render<br/>rows across every core"]
        kernel["kernel<br/>eight pixels at a time"]
    end

    you -- "scroll, drag, keys" --> app
    app -- "the view changed" --> session
    app -- "scene and pointer" --> ahead
    ahead -- "likely scenes" --> store
    store -- "a picture or a guess" --> app
    session == "job + ticket" ==> render
    render -- "x, y, limit" --> kernel
    render == "outcome" ==> session
    session -. "live generation:<br/>stop if it changes" .-> render
    session -- "keep" --> store
```

The thick arrows are channels that hold one item each. The dotted one is an
atomic integer. `desk` joins the two sides, and `main` connects them to a real
window and a worker thread.

| Module     | Job                                                         |
| ---------- | ----------------------------------------------------------- |
| `viewport` | View arithmetic and the zoom ladder, in refinement types    |
| `kernel`   | The escape-time iteration and colours, as a service         |
| `palette`  | Escape counts to colours                                    |
| `render`   | Rendering a scene, and placing old pixels in a new one      |
| `session`  | The optimistic protocol, without pixels, threads or clocks  |
| `ahead`    | The list of views that input is likely to ask for           |
| `store`    | Finished pictures, and guesses pieced together from them    |
| `app`      | Input handling and drawing; it neither renders nor waits    |
| `desk`     | One turn of the window loop, and shutdown, without a window |
| `main`     | The loop that connects the window, the store and the worker |

## What happens when you scroll

Each change of view starts a new *generation*. There are two ways to answer it.

```mermaid
sequenceDiagram
    actor You
    participant W as 🌞 Window
    participant S as 📚 Store
    participant P as 🧐 Worker

    You->>W: scroll!
    W->>W: open generation 42
    W--)P: generation 41 is over, drop it
    W->>S: do we have this view?

    alt We saw you coming
        S-->>W: here it is, full quality
        W-->>You: exact picture, nothing rendered
    else You surprised us
        S-->>W: no, but these bits overlap
        W-->>You: a guess, right now
        W->>P: ticket: generation 42
        P-->>W: finished
        W->>W: still generation 42?
        W-->>You: exact picture
    end

    Note over W,P: All quiet. Time to be sneaky.
    loop Until every likely view is ready
        W->>P: ticket: ahead of input
        P-->>S: one for later
    end
```

A **guess** iterates nothing. For each pixel it looks up the best-matching
stored picture that covers the spot, by how close its sample spacing is to the
one wanted. The neighbouring screens match exactly, so a drag has no blank edge
once they are ready.

If the last frame suggests that a full one would take longer than 50 ms, the
worker goes through coarser stages first: 1/8, 1/4 or 1/2 resolution, whichever
is worth showing, and then each finer one.

## The life of a ticket

The worker has at most one job at a time, and every job carries a ticket: its
generation, its stage, and whether it is for the window or ahead of input.
`Session.settle` decides what becomes of the result.

```mermaid
stateDiagram-v2
    state "🎟️ Issued" as Issued
    state "🎨 Painting" as Painting
    state "🤔 Settling" as Settling
    state "🖼️ On screen" as Commit
    state "📚 In the store" as Keep
    state "🗑️ Forgotten" as Discard

    [*] --> Issued
    Issued --> Painting
    Painting --> Settling: every row done
    Painting --> Settling: outdated, rows skipped
    Settling --> Commit: whole, current, for the window
    Settling --> Keep: whole, but outdated or ahead of input
    Settling --> Discard: rows missing
    Commit --> Keep: something newer replaces it
    Commit --> [*]
    Keep --> Commit: you went where we guessed
    Keep --> [*]
    Discard --> [*]
```

Before each row, the worker checks that its generation is still live. An
outdated job therefore stops within a row, instead of holding up the one that
you are waiting for.

The store keeps full-resolution pictures only. A picture depends solely on its
`Scene`: the view, iteration setting, palette and size in pixels. It can never
go out of date, only out of fashion. Up to 512 MiB are kept, and the oldest that
are not in the current plan go first.

## Reading your mind

Once the window has all it wants, `ahead` lists up to 18 scenes, likeliest
first. The worker takes them one at a time.

```mermaid
flowchart TD
    here(("📍 You<br/>are here"))

    here --> first["1️⃣ One zoom step in, one out"]
    first --> sides["2️⃣ Screens beside, above and below"]
    sides --> second["3️⃣ The second step each way"]
    second --> corners["4️⃣ The four corner screens"]
    corners --> rest["5️⃣ Steps three, four and five"]
    rest --> nap["😴 Nothing left: stop polling"]

    nap -- "the pointer moves:<br/>new zooms to prepare" --> here
    nap -- "the view changes:<br/>new everything" --> here
```

Zooms are left out until the pointer has rested for about 100 ms, since every
point it passes would need its own.

This works only if input lands *exactly* on a prepared view. Zooming therefore
climbs a ladder, whose rungs are the Fibonacci numbers and their reciprocals.
Every rung is computed from the foot of the climb, not from the previous view,
so the prediction and the real thing are the same down to the last bit.

```mermaid
flowchart LR
    o3["1/5"] --- o2["1/3"] --- o1["1/2"] --- foot(("🐇<br/>1×"))
    foot --- i1["2×"] --- i2["3×"] --- i3["5×"] --- i4["8×"]
    i4 --- i5["13×"] --- more["🐇🐇🐇<br/>and so on"]
```

## Types and effects

Two features of Blood carry much of the weight.

**Refinement types** put limits in the type instead of in a comment. A `Span`
cannot be so small that neighbouring pixels are the same number, and a `Dim`
cannot be zero. `View` is made of such types, so nothing downstream has to
check.

**Effects** make a function say what it touches. Rendering
`needs { Tasks, Clock, Kernel }`, and the protocol in `session` needs nothing at
all, which is why it can be model-checked. `main` supplies the real services;
tests supply other ones.

## Working with Blood 0.0.22

- **Blood's own packages are workspace members.** The compiler refuses inline
  assembly in fetched packages, and `ui` needs some on Linux
  ([anomalyco/blood#229](https://github.com/anomalyco/blood/issues/229)).
  `make deps` checks them out, unmodified, at a pinned commit.
- **The cross is drawn, not set.** The window host has no such cursor shape and
  cannot hide the system one.
