-- Generated with ruby search.rb
theorem map_join {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  exact fun _ _ => hordinary
#print axioms map_join
theorem map_length {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  exact fun _ _ => hordinary
#print axioms map_length
theorem select_join {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  exact fun _ _ => hordinary
#print axioms select_join
theorem select_length {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true) (hordinary : ordinary = true)
    (x y : V)
    (produce : sourceOK = true → (true = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  exact fun _ _ => hordinary
#print axioms select_length
theorem rotate_join {V : Type} (array string : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true)
    (x y : V)
    (produce : sourceOK = true → (false = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → string y) : string y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro h; cases h
#print axioms rotate_join
theorem rotate_length {V : Type} (array integer : V → Prop)
    (sourceOK sinkOK ordinary nonempty : Bool) (hsourceOK : sourceOK = true) (hsinkOK : sinkOK = true)
    (x y : V)
    (produce : sourceOK = true → (false = true → nonempty = true → ordinary = true) → array x)
    (consume : sinkOK = true → array x → integer y) : integer y := by
  apply consume hsinkOK
  apply produce hsourceOK
  intro h; cases h
#print axioms rotate_length
