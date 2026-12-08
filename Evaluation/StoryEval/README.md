# Story eval

Writes the recap of every trip on a connected iPhone with each writer (on device, Private Cloud Compute when the app
can use it, and Claude Opus 5.5 through the relay when it is configured), without saving it, and reports title, intro,
day names, highlights and latency side by side. It runs in the Debug app (`-storyEval`): in the simulator the same request failed
(`LanguageModelError -1`, `ModelManagerError 1026`) while text indexing worked.

```
Evaluation/StoryEval/run-device.sh <device identifier>            # on device only, free
CLAUDE=1 Evaluation/StoryEval/run-device.sh <device identifier>   # also Claude: spends API credit
```

The report quotes the journal: `report-*.md` is ignored by git, and results below describe it without quoting.

## Results

These runs predate the recap: the schema asked for a story of a few paragraphs, with no day names. They still hold
for grounding and latency; the recap needs its own run.

Two trips (1 and 4 entries), iPhone 17, iOS 27, on-device model.

| Trip | Latency | Highlights | Invented facts |
|---|---|---|---|
| 1 entry | 3.6 s | 1, a real entry | none; one sentence of mood the note didn't state ("carried that quiet energy") |
| 4 entries | 3.6 s | 4, all real entries | none: rain, the view, the meal and the juice are all in the notes |

What it showed:
- Highlights are labels from a schema that lists only the trip's entries, so each one opens a real memory.
- The model keeps to the notes but colours them: it adds a feeling or a reading ("felt like home away from home" for
  a note that wishes the juice were sold at home). Fine for a retelling, worth watching on longer trips.
- With one entry, the caption repeats the note. A story needs a few memories to be worth a tap.
- These trips are tiny. The on-device writer trims notes when a trip doesn't fit its 8k context; a real two-week trip
  is where the two writers will differ most.

### On device vs Claude

The same two trips (2 and 4 entries), same schema and highlights, each writer twice.

| | On device | Claude Opus 5.5 |
|---|---|---|
| Latency | 2.6–4.0 s | 6.2–8.5 s |
| Length | 3–4 sentences | 3–4 short paragraphs |
| Reads the notes right | No: turned "wish we had it back home" into "a taste of home", in every run | Yes |
| Adds context | Never (told not to) | A sentence about the town or the dish, when it is well known |
| Invented what the user did | No | No |
| Cost | Free | About a cent per short trip |

What it showed:
- The small model's misreading repeated across runs: it isn't noise, it is the model's limit with idioms.
- Claude's first version narrated the app itself ("the tags you saved mention a sunset"). One instruction line ("never
  mention entries, tags, notes, labels or the journal") removed it in both following runs.
- One Claude run failed as `offline` on a dropped connection and worked on the next try: a cloud story needs a retry
  path that the on-device one doesn't.
