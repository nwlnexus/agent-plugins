---
name: grilling
description: Interview the user in rounds about a plan, design, decision or idea until every branch of the decision tree is settled. Use when asked to grill, stress-test or poke holes in a plan, when a request leaves real decisions open before work can start, or when another skill needs the user's decisions gathered. Asks every question that is answerable now in one numbered round, each with a recommended answer, looks facts up itself, and acts only once the user confirms shared understanding.
---

# Grilling

Reach a shared understanding with the user before acting. Treat the plan as a **decision tree**: each decision
opens the decisions that depend on it.

## Rounds

The **frontier** is every open decision whose prerequisites are already settled: the questions you can ask now
without guessing at answers you have not heard. Ask the whole frontier in one round, then wait.

Format a round like this:

```text
Q1. <short title>
<the question, with the options when there are some>
Recommended: <your answer, and why in one line>

Q2. <short title>
...
```

Word each question so that "yes" accepts your recommendation. The user can then reply "yes to all but Q3: ..." from
a phone. A question that depends on another question still open in this round belongs in a later round.

After each round, recompute the frontier: settled decisions unlock the ones that hung on them. Ask the next round.
Ask in plain chat, as open questions; a picker with fixed choices narrows answers the user had not thought of yet.

## Facts are yours, decisions are theirs

Never ask the user for a fact you can look up: a file, a config value, the current behaviour, what a tool supports,
what an issue says. Look it up, or send a subagent with a fresh context to find it, and state the fact in the round
where it matters. Put every **decision** to the user and wait for their answer; never answer one on their behalf.

## Done

The grilling is done when the frontier is empty: every branch visited, every fact looked up, nothing silently
assumed. Summarise the decisions in a short list and ask the user to confirm. Act only after they confirm. When the
user says to wrap up early, list what is still open and the default you will use for each.

When the outcome is work for a long task, put the decisions in the issue (its Done when, scope and out of scope),
so the session that does the work starts from them.
