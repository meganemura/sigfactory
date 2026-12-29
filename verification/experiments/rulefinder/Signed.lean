-- Generated with ruby cover.rb
theorem signed_map_join_0 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_map_join_0
theorem signed_map_join_1 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hnonempty : nonempty = false)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_map_join_1
theorem signed_map_length_0 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_map_length_0
theorem signed_map_length_1 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hnonempty : nonempty = false)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_map_length_1
theorem signed_select_join_0 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_select_join_0
theorem signed_select_join_1 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hnonempty : nonempty = false)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_select_join_1
theorem signed_select_length_0 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_select_length_0
theorem signed_select_length_1 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hnonempty : nonempty = false)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_select_length_1
theorem signed_rotate_join_0 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true)
    (x y : V)
    (produce : sourceOK = true → (false = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_rotate_join_0
theorem signed_rotate_length_0 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true)
    (x y : V)
    (produce : sourceOK = true → (false = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hy hn
  first | assumption | contradiction | cases hnonempty.symm.trans hn
#print axioms signed_rotate_length_0
