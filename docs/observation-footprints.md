# Where a Ruby value can travel

A slot describes an observation. Different references to the same object
share its heap slots. A changed slot also invalidates each fact that reads
it, transitively. The default footprint is the entire set of slots.

| Route | Evidence in CoreRuby | Reads and writes to account for |
| --- | --- | --- |
| Object identity and instance variables | State.heap, Eval.ivarRead and Eval.ivarWrite | Check presence and class as well as the field. Evaluate the RHS first. Use object identity across aliases. |
| Ordinary dispatch | Eval.callRecv and Eval.callSelf | Evaluate receiver, arguments and block in order. Read the actual object's class, every possible ancestor edge and the selected body. Include effects of the body on its receiver. |
| Arguments, results and locals | EvalList, EvalOpt and Outcome.val | A call supplies values even if the callee definition does not change. Argument binding and captured locals are absent from State. An endpoint comparison cannot certify them. |
| Inheritance and mixins | AncTrans and Eval.mixin | Changing one ancestor list affects lookups from descendants and includers. Include hooks separately. |
| Definition replacement and aliases | State.methods and Eval.aliasMethod | Read the old entry at copy time. Write the new entry. A later replacement need not change the copy. |
| Singleton methods | Eval.singletonDef and Eval.singletonCall | Keep the singleton table separate. Include argument evaluation and the class object used for self. |
| Constants | Eval.constAlias | Track the binding itself and all lookups using it. Dynamic resolution and missing-constant hooks need separate evidence. |
| Block self and bound methods | EvalOpt evaluates an expression on the caller. No stored closure or Method value. | Rebinding self, capturing a receiver and calling a saved body later require evidence beyond ordinary lookup. |
| Collection mutation | No dedicated array or hash cells | An alias may mutate a container without changing the reference in an instance variable. Include contents, keys and callbacks. |
| Control and annotations | lit, seq, seqExhausted, branchTrue, branchFalse, loopDone, loopStep, given | Include conditions, every executed iteration and nested evaluations. Only a normal outcome supplies a value. |
| External code and unknown nodes | ext, havocAt, havoc | Include evaluations before the library step. Unrestricted library effects, generated code and missing paths reach every slot unless independently bounded. Exhaustion supplies no Ruby value. |

A final state can hide a write followed by restoration. A result or parameter
claim needs evidence at the instant of observation, including in nested calls.

## What the proof covers

[ObservationFootprint.lean](../verification/lean/ObservationFootprint.lean)
projects the heap, class, ordinary and singleton tables, ancestor lists and
constant bindings from the actual Core Ruby state. The proof of
`footprint_bounded` checks every constructor of `Eval`. Only literals, field
reads, literal field assignments, mixins, singleton definitions and aliases
have a narrow bound. For example, a mixin here is the single operation
`State.addAncestor`. A Ruby call which may run a callback does not qualify.

`kept_at_every_prefix` applies to a trace whose boundaries are explicit.
`field_checked` and `typed_read` connect a field claim to a returned value.
The example changes the price of one cart and reads the other. General
claims still require a proof of `Checked`. No parameter binding, collection
contents or Ruby source translation is certified by this example.
