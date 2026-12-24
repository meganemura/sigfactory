# Open questions

A question that [the goals](../goals.md) do not settle is written here, and the work goes on.

When a rule or a type is in doubt, read the goals first.
Where they settle it, do what they say and write nothing here.
Where they do not, take the safe side: leave the place `untyped`, report nothing, and add a file to this folder.
Nobody waits for an answer, and no setting is added so that both answers can stay in the code.

## One file per question

Each question is one file, named after what is unsure, such as `string-column-arguments.md`.
One file per question means that two branches that each add a question do not conflict.

A file has four parts, each short:

```markdown
# <the question, as one sentence that ends with a question mark>

## What is unsure

What the goals leave open, with the smallest Ruby example that shows it.

## What the code does now

The safe side that was taken, and where: the file and the method.

## Size

What was measured, on which applications and at which commit:
the places that stay `untyped` for it, or the lines of the check that it holds back.
"Not measured" where nothing was.

## What would settle it

The finding that lets the code change: a number, a counterexample, a proof, or a decision on the goals.
```

## Rules

- A file states facts about sigfactory and the [target applications](../goals.md#target-applications). It names no other application.
- A question is closed by the change that settles it: that pull request deletes the file, and says in its description what settled it. Where the goals had to change, the same pull request changes them.
- A question answered with "leave it as it is" keeps its file, with the decision and its day at the head, so that nobody asks it again.
- A question nobody measured is still worth a file. Write "Not measured" and what would measure it.
- A file is not a plan and not a log. What was tried goes into the commit that tried it.
