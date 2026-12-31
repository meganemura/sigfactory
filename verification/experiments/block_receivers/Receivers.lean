namespace Receivers

variable {A : Type}

-- Each normal step consumes one element. The next snapshot need not
-- be a suffix, but every remaining value must come from that suffix.
inductive Visits (dispatch : A → A → Prop) (bind : A → A → Prop) :
    List A → List A → Prop where
  | stop (xs) : Visits dispatch bind xs []
  | step {x y z xs rest seen} (send : dispatch x y) (localRead : bind y z)
      (remaining : ∀ a ∈ rest, a ∈ xs)
      (tail : Visits dispatch bind rest seen) :
      Visits dispatch bind (x :: xs) (z :: seen)

theorem covered {dispatch bind : A → A → Prop} {xs seen : List A}
    (safe : A → Prop)
    (sendSafe : ∀ x y, safe x → dispatch x y → safe y)
    (bindSafe : ∀ y z, safe y → bind y z → safe z)
    (run : Visits dispatch bind xs seen)
    (start : ∀ x ∈ xs, safe x) :
    ∀ z ∈ seen, safe z := by
  induction run with
  | stop => simp
  | step send localRead remaining tail ih =>
    intro z hz
    rcases List.mem_cons.mp hz with rfl | member
    · exact bindSafe _ _ (sendSafe _ _ (start _ (by simp)) send) localRead
    · exact ih (fun a ha => start a (List.mem_cons_of_mem _ (remaining a ha))) z member

-- Equality of the input and delivered value alone does not constrain
-- the value that reaches the call after a local reassignment.
example : Visits Eq (fun _ _ => True) [true] [false] :=
  .step (y := true) (rest := []) rfl trivial (by simp) (.stop [])

example : Visits (fun _ _ => True) Eq [true] [false] :=
  .step (y := false) (rest := []) trivial rfl (by simp) (.stop [])

end Receivers
