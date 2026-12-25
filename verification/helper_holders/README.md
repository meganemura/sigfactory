# Who answers a name ahead of the helper that defines it

A helper calls `hna`, which another helper of the app defines. A test, a script, a page, or a class that holds the first helper may answer `hna` with a value of another class.

`shop_cases.rb`: 22 such holders beside those of `test/probes/helper-answers`, each with helpers of its own. Some take the types of every helper in the shop, so run them in small groups: `ONLY=hna,hnc,hne`.

At 38e58784b 20 of 22 are right: 19 leave the result untyped, and a controller's `helper_method` is joined into the type. The other two are stubs in a test, `allow(helper).to receive(:hnb).and_return(1)` and `stub(:hnh, 1) { ... }`. The type keeps `String` there. Whether a stub counts is an open question of the project and no fault of this rule.
