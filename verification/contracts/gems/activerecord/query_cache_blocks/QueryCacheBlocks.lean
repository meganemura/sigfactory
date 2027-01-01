/- A block that runs with the query cache on or off, for every value.

   The class hands the block to its pool where it has a connection, and
   yields itself elsewhere. The pool sets the cache, yields, and sets the
   cache back in an `ensure`, whose value Ruby drops. -/
namespace Sigfactory.QueryCacheBlocks

/-- `begin; yield; ensure; ...; end` gives the value of the body. -/
def ensured {α β : Type} (body : α) (_after : β) : α := body

/-- The method of the class, where `connected` says which way it takes. -/
def run {α β : Type} (connected : Bool) (value : α) (setBack : β) : α :=
  if connected then ensured value setBack else value

theorem gives_what_the_block_gives {α β : Type} (connected : Bool) (value : α) (setBack : β) : run connected value setBack = value := by
  cases connected <;> rfl

/-- Whether the value that came back was the block's own. -/
inductive Came where
  | same | other
  deriving DecidableEq

def agrees (seen : List (Bool × Came)) : Bool :=
  seen.any (·.1) && seen.any (!·.1) && seen.all (fun row => decide (row.2 = run row.1 Came.same ()))

theorem agrees_sound (seen : List (Bool × Came)) (h : agrees seen = true) : ∀ row ∈ seen, row.2 = .same := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  intro row member
  exact (h.2 row member).trans (gives_what_the_block_gives _ _ _)

end Sigfactory.QueryCacheBlocks
