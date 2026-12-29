-- Generated with ruby split.rb
theorem split_map_join_0 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (called : Prop) (_shape : called → true = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_map_join_0
theorem split_map_join_1 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hnonempty : nonempty = false) (hskipsEmpty : skipsEmpty = true)
    (x y : V)
    (called : Prop) (_shape : called → true = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_map_join_1
theorem split_map_length_0 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (called : Prop) (_shape : called → true = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_map_length_0
theorem split_map_length_1 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hnonempty : nonempty = false) (hskipsEmpty : skipsEmpty = true)
    (x y : V)
    (called : Prop) (_shape : called → true = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_map_length_1
theorem split_select_join_0 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (called : Prop) (_shape : called → true = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_select_join_0
theorem split_select_join_1 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hnonempty : nonempty = false) (hskipsEmpty : skipsEmpty = true)
    (x y : V)
    (called : Prop) (_shape : called → true = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_select_join_1
theorem split_select_length_0 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (called : Prop) (_shape : called → true = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_select_length_0
theorem split_select_length_1 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hnonempty : nonempty = false) (hskipsEmpty : skipsEmpty = true)
    (x y : V)
    (called : Prop) (_shape : called → true = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_select_length_1
theorem split_rotate_join_0 {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true)
    (x y : V)
    (called : Prop) (_shape : called → false = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_rotate_join_0
theorem split_rotate_length_0 {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true)
    (x y : V)
    (called : Prop) (_shape : called → false = true)
    (_skip : skipsEmpty = true → nonempty = false → ¬called)
    (produce : sourceOK = true → (called → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro hc
  first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
#print axioms split_rotate_length_0
