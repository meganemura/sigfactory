import Lean

open Lean Compiler LCNF
namespace ExportRuby

def varId (v : FVarId) : Json := toJson v.name.toString
partial def shape (e : Expr) : Json :=
  match e with
  | .sort _ => "Type"
  | .forallE _ domain target _ => .arr #["arrow", shape domain, shape target]
  | .fvar v => .arr #["parameter", varId v]
  | .bvar i => .arr #["bound", toJson i]
  | _ => .arr ((#[toJson (e.getAppFn.constName?.getD .anonymous).toString]) ++ e.getAppArgs.map shape)


def param (p : Param .pure) : Json :=
  .arr #[varId p.fvarId, toJson p.binderName.toString, shape p.type]

def arg : Arg .pure → Json
  | .fvar v => varId v
  | .erased => .null
  | .type t _ => if t.isForall then .arr #["functionType"] else .null

def rhs (result : Expr) : LetValue .pure → CoreM Json
  | .lit (.nat n) => pure (.arr #["nat", toJson n])
  | .lit (.str s) => pure (.arr #["str", toJson s])
  | .erased => pure (.arr #["erased"])
  | .proj t n v _ => pure (.arr #["proj", toJson t.toString, toJson n, varId v])
  | .const n _ args _ => pure (.arr #["call", toJson n.toString, .arr (args.map arg)])
  | .fvar v args => do
    if result.isForall || result.getAppFn.isFVar then throwError "unsupported function-valued local application"
    pure (.arr #["apply", varId v, .arr (args.map arg)])
  | _ => throwError "unsupported literal or instruction"

partial def code : Code .pure → CoreM Json
  | .return v => return .arr #["return", varId v]
  | .let d k => return .arr #["let", varId d.fvarId, toJson d.binderName.toString,
      ← rhs d.type d.value, ← code k]
  | .fun d k _ => return .arr #["fun", varId d.fvarId, .arr (d.params.map param),
      ← code d.value, ← code k]
  | .jp d k => return .arr #["join", varId d.fvarId, .arr (d.params.map param),
      ← code d.value, ← code k]
  | .jmp v args => return .arr #["jump", varId v, .arr (args.map arg)]
  | .cases c => do
    let alts ← c.alts.mapM fun
      | .alt name ps k _ => do pure (Json.arr #[toJson name.toString, .arr (ps.map param), ← code k])
      | .default k => do pure (Json.arr #[.null, .arr #[], ← code k])
    return .arr #["case", varId c.discr, toJson c.typeName.toString, .arr alts]
  | .unreach _ => return .arr #["unreachable"]

def extract (name : Name) : CoreM Json := do
  let some d ← getDeclAt? name .base | throwError "missing compiled definition {name}"
  let .code body := d.value | throwError "external definition {name}"
  return .arr #[toJson name.toString, .arr (d.params.map param), ← code body, shape d.type.getForallBody]

end ExportRuby

namespace ExportRuby

partial def calls (body : Code .pure) : Array Name := Id.run do
  match body with
  | .let d k =>
    match d.value with
    | .const n .. => return (calls k).push n
    | _ => return calls k
  | .fun d k _ | .jp d k => return calls d.value ++ calls k
  | .cases c => return c.alts.flatMap fun
      | .alt _ _ k _ | .default k => calls k
  | _ => return #[]

/-- Keep compiler-generated specializations. Constructors and primitives
remain references that the target must handle or reject. -/
def graph (roots : Array Name) (scope : Name) : CoreM (Array Json) := do
  let mut todo := roots
  let mut visited : NameSet := {}
  let mut result := #[]
  repeat
    let some n := todo.back? | break
    todo := todo.pop
    if visited.contains n then continue
    visited := visited.insert n
    result := result.push (← extract n)
    let some d ← getDeclAt? n .base | throwError "missing definition {n}"
    let .code body := d.value | throwError "external {n}"
    for m in calls body do
      if scope.isPrefixOf m || m.toString.contains "._at_." then
        if let some (.ctorInfo _) := (← getEnv).find? m then continue
        todo := todo.push m
  return result

end ExportRuby

namespace ExportRuby

def fieldTypes : Expr → List Json
  | .forallE _ t rest _ => shape t :: fieldTypes rest
  | _ => []

def fieldNames : Expr → List String
  | .forallE n _ rest _ => n.toString :: fieldNames rest
  | _ => []

def layout (name : Name) : CoreM Json := do
  let .inductInfo ind ← getConstInfo name | throwError "expected inductive {name}"
  let variants ← ind.ctors.mapM fun ctor => do
    let .ctorInfo info ← getConstInfo ctor | throwError "expected constructor {ctor}"
    let fields := (fieldNames info.type).drop info.numParams
    unless fields.length == info.numFields do throwError "field count for {ctor}"
    pure (Json.arr #[toJson ctor.toString, toJson fields, toJson ((fieldTypes info.type).drop info.numParams)])
  return .arr #[toJson name.toString, toJson variants]

end ExportRuby
