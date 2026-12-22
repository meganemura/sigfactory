# A text that a macro evaluates, and the methods of a list

`Sigfactory::WrappedLists` leaves out the refusals of a call on an element of `Array(value)`, unless a text of the app gives a method of the list another body. An app often holds a macro in the shape of Action Text's `has_rich_text`: a method that hands `class_eval` a text with the name of the attribute in it. Read without its calls, that eval says neither a name nor an owner. Kept as "any name on any class", it keeps every refusal. Let be, it hides a macro that does replace `Array#each`.

Neither is needed. `Sigfactory::Redefined` reads such a text already: where every call of the macro passes a literal, the eval defines the names those literals make, and nothing else. What stopped it here is the default `strict_loading: strict_loading_by_default`. A default that is no literal counts as code that may change the name first (`Redefined.runs_first?`).

A default that is a call by a bare name, with no receiver, no argument, and no block, is handed nothing of the frame it runs in. It can neither write the parameter nor change the string that the parameter holds. What is left is a way to the frame's Binding, which `FrameWrites` asks of the texts, and `binding`, the evals, and the sends themselves, which stay as they are.

So the condition is in two parts:

1. An eval with no name keeps every refusal, whoever its owner is.
2. A default that is a bare call does not hide the names of a text macro, where `FrameWrites` finds no place.

`rows.rb` holds 16 macros and asks Ruby what became of `Array#each`. With the eval let be, 10 of them replace it while the refusal goes. With both parts, in a scratch copy, none does, and the four ordinary macros still lose the refusal.

The second part also gives types back to other rules that read text macros, so it needs its own review there. No application was measured.
