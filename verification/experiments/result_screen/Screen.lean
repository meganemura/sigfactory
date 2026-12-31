import CoreRuby

namespace ResultScreen
open Sigfactory.CoreRuby

def viable (oracle : Expr → Option Ty) : Expr → Bool
  | .lit t => (oracle (.lit t)).isSome
  | .ivarRead _ => true
  | .seq _ tail => viable oracle tail
  | .branch _ left right => viable oracle left && viable oracle right
  | .call none _ [] none => true
  | _ => false

theorem necessary (fuel : Nat) (gamma : List String) (oracle : Expr → Option Ty)
    (reach sub : Reach) (p : Program) (c : ClassId) (e : Expr) (ts : List Ty)
    (h : inferExprResultTy fuel gamma oracle reach sub p c e = some ts) :
    viable oracle e = true := by
  match e with
  | .lit t =>
    cases ht : oracle (.lit t) <;> simp [viable, inferExprResultTy, ht] at *
  | .ivarRead _ => rfl
  | .seq _ tail =>
    rw [inferExprResultTy] at h
    exact necessary fuel gamma oracle reach sub p c tail ts h
  | .branch _ left right =>
    rw [inferExprResultTy] at h
    split at h
    · rename_i xs ys hl hr
      exact Bool.and_eq_true_iff.mpr
        ⟨necessary fuel gamma oracle reach sub p c left xs hl,
         necessary fuel gamma oracle reach sub p c right ys hr⟩
    · contradiction
  | .call recv _ args blk =>
    cases recv <;> cases args <;> cases blk <;> simp [viable, inferExprResultTy] at *
  | .ivarWrite .. | .loop .. | .mixin .. | .singletonDef .. | .singletonCall ..
  | .constAlias .. | .aliasMethod .. | .ext .. | .given .. | .havocAt .. | .havoc .. =>
    simp [inferExprResultTy] at h
termination_by e

theorem methodNecessary (gamma : List String) (oracle : Expr → Option Ty)
    (reach sub : Reach) (p : Program) (c : ClassId) (m : MethodName) (ts : List Ty)
    (h : inferResultType gamma oracle reach sub p c m = some ts) :
    ∃ body, p.uniqueMethodBody reach c m = some body ∧ viable oracle body = true := by
  unfold inferResultType at h
  rw [inferResultTypeFuel] at h
  split at h
  · contradiction
  · split at h
    · contradiction
    · rename_i body hb
      exact ⟨body, hb, necessary _ _ _ _ _ _ _ _ _ h⟩

end ResultScreen
