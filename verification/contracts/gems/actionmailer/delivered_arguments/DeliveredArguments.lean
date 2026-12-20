/- What deliver_later hands a mailer's action, for every application.

   MessageDelivery#enqueue_delivery hands the delivery job the mailer's
   name, the action, and the arguments of the class call, and
   MailDeliveryJob#perform calls the class method of that action again
   with the arguments Active Job gives back, which the class call hands
   on to the instance action (the mailer actions contract). Active Job's
   serialize_argument keeps nil, true, false, an Integer, and a Float,
   keeps a String whose class is String, writes a String of another
   class through a serializer, a Symbol through its own serializer, and
   a record as its Global ID; deserialize_argument gives back a JSON
   string as a String, the Symbol serializer's value as a Symbol, and a
   Global ID as what the locator finds, which the default locator gets
   from the class's find.

   So, where the app registers no serializer and no locator of its own,
   each argument of a class the contract types comes back as a value of
   a class its type holds (`carried_comes_back`): the class of a plain
   value, String for any String, and the model's class for a record. A
   String of another class is the one value that changes class, which
   is why a type naming such a class is not carried. Ruby decodes the
   observations of one run. -/
namespace Sigfactory.DeliveredArguments

/-- The classes the contract tells apart. `C` names models. -/
inductive Value (C : Type) where
  | nil
  | bool (b : Bool)
  | integer
  | float
  | symbol
  | string
  | stringOf (subclass : Nat)
  | record (model : C)
  deriving DecidableEq

/-- What a queue keeps, as serialize_argument writes it. -/
inductive Kept (C : Type) where
  | plain (v : Value C)
  | symbolValue
  | serializedString
  | globalId (model : C)

section
variable {C : Type}

/-- serialize_argument, for the classes the contract types, where the
    app adds no serializer: a String of another class has none but its
    own, and goes as a plain String. -/
def serialize : Value C → Kept C
  | .nil => .plain .nil
  | .bool b => .plain (.bool b)
  | .integer => .plain .integer
  | .float => .plain .float
  | .symbol => .symbolValue
  | .string => .plain .string
  | .stringOf _ => .serializedString
  | .record m => .globalId m

/-- deserialize_argument, with the default locator, which calls the
    model class's find. -/
def deserialize : Kept C → Value C
  | .plain v => v
  | .symbolValue => .symbol
  | .serializedString => .string
  | .globalId m => .record m

/-- A class the contract carries: any but a String of another class. -/
def carried : Value C → Bool
  | .stringOf _ => false
  | _ => true

/-- Each carried value comes back as itself. -/
theorem carried_comes_back (v : Value C) (h : carried v = true) : deserialize (serialize v) = v := by
  cases v <;> simp_all [carried, serialize, deserialize]

/-- A String of another class comes back as a String, which a type of
    String holds and a type of its own class does not. -/
theorem a_string_of_another_class_comes_back_as_string (n : Nat) :
    deserialize (serialize (Value.stringOf n : Value C)) = .string := rfl

end

/-- The classes of the conformance's run, as it saw them. -/
inductive Seen where
  | asModelled
  | other
  deriving DecidableEq

/-- What the conformance saw: every class came back as the model says. -/
def agrees (seen : Seen) : Bool := decide (seen = .asModelled)

theorem agrees_sound (seen : Seen) (h : agrees seen = true) : seen = .asModelled := by
  simpa [agrees] using h

end Sigfactory.DeliveredArguments
