import DeriveShop

open Sigfactory.CoreRuby Sigfactory.CoreRuby.Chain Sigfactory.CoreRuby.Chain.Shop

def main : IO Unit := do
  let examples := [
    deriveIvar [] literal reach sub cart "Cart" "@count",
    deriveResult [] literal reach sub cart "Cart" "price",
    some (ofUnion [.int, .str, .nil, .bool, .sym])]
  for exampleType in examples do
    match emit exampleType with
    | some text => IO.println ("RBS " ++ text)
    | none => throw (IO.userError "unexpected refusal")
  -- Exercise the raw renderer separately from the guarded emission path.
  IO.println ("RBS " ++ (ofUnion [.named "Shop::Cart", .untyped]).render)
