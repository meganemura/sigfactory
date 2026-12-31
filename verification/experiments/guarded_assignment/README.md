# Guarded instance variable assignment

For an ordinary instance variable read, these expressions agree when
evaluated for their value and effects:

    @slot ||= rhs      (@slot || (@slot = rhs))
    @slot &&= rhs      (@slot && (@slot = rhs))

The guard takes the second operand for a falsey value in the first row
and for a truthy value in the second. The assignment must use the state
left by the right operand, which can itself change the slot or freeze
the receiver. An abrupt exit skips the write.

Assignment.lean models a pure, total slot read and arbitrary stateful
right operands and writes. State can include a trace and slot presence.
An error carries an abrupt exit and its resulting state. The expand
theorem gives equality of evaluations. The outer_iff theorem characterizes
when the write can move outside the branch: writing back the original
value must succeed invisibly on every skipped path.

The replay checks 600 combinations of initial presence and value,
frozen state, operator, right operand behavior and value. It compares
the result or exception, evaluation count, slot presence and value,
and final frozen state. The inner form agrees throughout. Moving the
write outside changes 150 frozen cases and creates a previously absent
slot in 25 cases where the original skips the write.

This is a result about evaluation of an expression. The last controls
show why a source transformation needs more care. Ruby's defined?
observes the syntactic category. Without parentheses around the entire
replacement, an enclosing && can change which branch runs. The model
also excludes receivers or indices that would be evaluated twice,
overloaded accessors and source location observations.

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/guarded_assignment/Assignment.lean)
    bundle exec ruby verification/experiments/guarded_assignment/replay.rb
