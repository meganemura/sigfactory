# Rejecting a subscription

The private method `ActionCable::Channel::Base#reject` in Action Cable 8.1.4.1
ends with its only expression, `@reject_subscription = true`. Ruby returns the
assigned value. No helper runs and a supplied block is ignored. A frozen
receiver can raise before returning. This says nothing about the later removal
of the subscription or the connection method that raises.

The gem alone writes the type. The certificate checks its return and the three
calls observed on a channel without opening a connection.
