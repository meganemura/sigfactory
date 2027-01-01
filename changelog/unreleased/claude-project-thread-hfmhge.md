- `sigfactory rbs --since REF` now exits 1 when a result, a parameter or an
  instance variable that had a type at REF is untyped, also where the change
  did not edit it. It says where each value comes from and prints the RBS
  that gives the earlier types back. A signature with `untyped` under `sig/`
  accepts a place. A change of the gems alone lists what they took and passes.
