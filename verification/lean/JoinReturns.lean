import CaseReturns

namespace Sigfactory.JoinReturns
open CaseReturns

inductive Target where
  | file | array
  deriving DecidableEq

def callee : Target → String
  | .file => "::File.join"
  | .array => "::Array#join"

def core : Target → String
  | .file => "(*path) -> String"
  | .array => "(?string? separator) -> String"

-- The normal-return premise is external. In particular the core RBS
-- alone does not establish that untyped values satisfy path coercion.
inductive ReturnValue where
  | text (s : String)
  | other

def StringResult (v : ReturnValue) : Prop := ∃ s, v = ReturnValue.text s

inductive Outcome where
  | raised
  | returned (v : ReturnValue)

def Contract (target : Target) (invoke : Target → Nat → Outcome) : Prop :=
  ∀ input v, invoke target input = .returned v → StringResult v

-- A tail call propagates a failed argument evaluation without dispatch.
def tailCall (invoke : Target → Nat → Outcome) (target : Target) : Option Nat → Outcome
  | none => .raised
  | some input => invoke target input

structure Evidence where
  key : String
  target : Target
  reached : List String
  declaration : String
  events : List String
  rounds : List (String × String)
  saved : String × String
  definitions : List (String × List String)

def Verified (e : Evidence) : Prop :=
  e.reached = [callee e.target] ∧ e.declaration = core e.target ∧
  e.events = ["c_call", "c_return"] ∧
  e.rounds = [result e.key, result e.key] ∧ e.saved = result e.key ∧
  e.definitions = [output e.key] ∧
  ∀ invoke, Contract e.target invoke → ∀ input v,
    tailCall invoke e.target input = .returned v → StringResult v

theorem verified (e : Evidence)
    (resolved : e.reached = [callee e.target]) (decl : e.declaration = core e.target)
    (observed : e.events = ["c_call", "c_return"])
    (stable : e.rounds = [result e.key, result e.key])
    (saved : e.saved = result e.key)
    (emitted : e.definitions = [output e.key]) : Verified e := by
  refine ⟨resolved, decl, observed, stable, saved, emitted, ?_⟩
  intro invoke contract input v h
  cases input with
  | none => contradiction
  | some args => exact contract args v h

end Sigfactory.JoinReturns
