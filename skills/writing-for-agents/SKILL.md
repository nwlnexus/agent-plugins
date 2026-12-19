---
name: writing-for-agents
description: How to write text an agent reads. Use when creating or editing a skill, an agent definition, CLAUDE.md, AGENTS.md, a session contract, a hook's injected context, or any doc an agent reaches through a pointer, and when pruning or reviewing such files.
---

# Writing for agents

Text an agent reads is a program for its behaviour. The aim is the same **process** on every run, not pretty
prose. These rules apply to every kind of such text; only the packaging differs.

## Two budgets

- **Context load**: text that is always loaded (CLAUDE.md, a skill description, a session contract, a hook's
  injected context) costs tokens and attention on every turn, whether or not it applies. Text injected into
  subagents costs that again in every subagent.
- **Human load**: what the person must remember exists and when to reach for it. Spend it where human judgement
  matters.

Material reached only through a pointer pays only for the pointer's line.

## Pointers

A **pointer** is a line in loaded context that names material outside it and says when to reach for it: a skill's
description, a CLAUDE.md line naming a doc. Its wording decides when the agent reaches the material and how
reliably. If something important is missed, sharpen the pointer first; inline the material only if that fails.

- Put the leading word first: the word that should trigger it.
- One trigger per distinct case. Synonyms for one case are one case written twice.
- Cut identity the target already states.

## Layout

- **Steps** are what the agent does, in order. **Reference** is what it consults. Steps sit at the top.
- Inline what every path needs; move what only some paths need into a separate file behind a pointer.
- Keep a concept's definition, rules and caveats under one heading, not scattered.
- A document that is simply too long thins attention even when every line is valid. Split it by path or by
  sequence.

## Completion criteria

End every step on a condition the agent can check: "one command you have already run that fails on this bug", not
"understand the bug". A vague criterion invites stopping early, pulled by the steps still ahead. Sharpen the
criterion first; if it cannot be sharpened and the agent still rushes, move the later steps behind a real context
boundary (a subagent or a hand-off), since text in the same context stays visible. Demanding criteria ("every
changed file accounted for") drive thorough work.

## Wording

- **Say what to do.** A prohibition puts the forbidden behaviour in context and makes it more likely. Write the
  target ("write one-line comments"). Keep a "never" only for a hard guardrail, and pair it with the positive form.
- **Leading words**: one well-known word that recruits what the model already knows (_tight_ loop, _red_ check,
  _tracer bullet_, _fog of war_) beats a sentence that describes it. Repeat the word, not the sentence.
- **A word too weak to change the default is a no-op.** "Be thorough" changes nothing; "relentless" might.

## Pruning

- **One meaning, one place.** A rule in two files costs twice, drifts apart and looks more important than it is.
  Keep one and point to it.
- **The environment is a source of truth.** Scripts, config, `--help` and the directory layout answer lookups
  without going stale. Write down only what the agent cannot find by looking: the unwritten convention, the reason
  behind a choice, the gotcha no config shows.
- **Hunt no-ops** sentence by sentence: does this line change behaviour compared with the model's default? If not,
  delete the whole sentence. When people disagree, run it both ways and compare.
- **Check relevance**: lines go stale when the behaviour they describe changes. Removing feels risky and adding
  feels safe, so stale layers build up unless you prune on every edit.

## Skills

- A **model-invoked** skill keeps a description the agent sees all the time: write it as a pointer, with the
  trigger cases. Use it when the agent or another skill must reach the skill on its own.
- A **user-invoked** skill (`disable-model-invocation: true`) costs no context but only the person can start it;
  its description is a one-line summary for them.
- Name a dependency as "load the `<name>` skill", not as a relative path into another skill's folder.
