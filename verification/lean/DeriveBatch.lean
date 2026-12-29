import DeriveLibrary
import DeriveArms

open Lean Sigfactory.CoreRuby Sigfactory.CoreRubyCheck

def answers (j : Json) : Except String Json := do
  if let .ok xs := j.getObjValAs? (List String) "leftArms" then
    let ys ← j.getObjValAs? (List String) "rightArms"
    return toJson (Chain.sameArms xs ys)
  if let .ok key := j.getObjValAs? String "signatureKey" then
    let e ← parseExpr (← j.getObjVal? "expr")
    let gamma ← parseHypotheses j
    return toJson (Chain.writeLibrary gamma key .int e)
  if let .ok args := j.getObjVal? "argumentInventory" then
    let exprs ← (← args.getArr?).mapM parseExpr
    return toJson (Chain.writeArgument exprs.toList)
  let p ← parseProgram (← j.getObjVal? "program")
  let reach ← parseReach (← j.getObjVal? "reach")
  let sub ← match j.getObjVal? "sub" with
    | .ok s => parseReach s
    | .error _ => pure (fun c k => c == k)
  let gamma ← parseHypotheses j
  let rule := (j.getObjValAs? String "rule").toOption.getD "ivar"
  let qs ← (← j.getObjVal? "queries").getArr?
  let rows ← qs.mapM fun q => do
    let owner ← q.getObjValAs? String "canon"
    let item ← q.getObjValAs? String (if rule == "ivar" || rule == "read" then "ivar" else "method")
    pure (toJson (Chain.dispatch rule gamma reach sub p owner item))
  return .arr rows

def batch (text : String) : Except String Json := do
  let plans ← (← Json.parse text).getArr?
  return .arr (← plans.mapM answers)

-- Running without a batch also checks this file during the proof build.
#eval show IO Unit from do
  if let some path ← IO.getEnv "DERIVE_BATCH" then
    let text ← IO.FS.readFile path
    match batch text with
    | .ok out => IO.println ("ANSWERS " ++ out.compress)
    | .error err => throw (IO.userError err)
