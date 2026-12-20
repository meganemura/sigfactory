import ArgumentBinding

/-!
Reads lines `params;positional;keywords;ok` that test/argument_binding_test.rb
writes from what the running Ruby did with each call, and says where the
proved `takes` disagrees. The proof says `takes` is Ruby 3's binding rule as
written in ArgumentBinding.lean; this run says that rule is what Ruby does.
-/

open ArgumentBinding

def parseParam (s : String) : Option Param :=
  match s.splitOn ":" with
  | ["req"] => some .req | ["opt"] => some .opt | ["rest"] => some .rest
  | ["keyrest"] => some .keyrest | ["nokey"] => some .nokey
  | ["key", n] => n.toNat?.map .key | ["keyreq", n] => n.toNat?.map .keyreq
  | _ => none

def nats (s : String) : List Nat := (s.splitOn ",").filterMap String.toNat?

def main (args : List String) : IO UInt32 := do
  let text ← IO.FS.readFile args.head!
  let mut total := 0
  let mut bad := 0
  for line in text.splitOn "\n" do
    if line.isEmpty then continue
    match line.splitOn ";" with
    | [p, n, ks, ok] =>
      let ps := (if p.isEmpty then [] else p.splitOn ",").filterMap parseParam
      let c : Shape := { positional := n.toNat!, keywords := nats ks }
      total := total + 1
      if takes ps c != (ok == "1") then
        bad := bad + 1
        IO.println s!"DIFF {line}"
    | _ => IO.println s!"bad line {line}"
  IO.println s!"{total} pairs, {bad} differ"
  return (if bad == 0 then 0 else 1)
