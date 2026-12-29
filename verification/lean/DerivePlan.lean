import ExpressionRules

namespace Sigfactory.CoreRuby.Chain

/-- The plan decoder supplies the two reach tables, the program and query.
Keep the initial nil in an instance variable's type, even before its first write. -/
def dispatch (rule : String) (gamma : List String) (reach sub : Reach)
    (p : Program) (owner item : String) : Option String :=
  match rule with
  | "ivar" => emit (deriveIvar gamma (chooseValue valueRules) reach sub p owner item)
  | "result" => emit (deriveResult gamma (chooseValue valueRules) reach sub p owner item)
  | _ => none

end Sigfactory.CoreRuby.Chain
