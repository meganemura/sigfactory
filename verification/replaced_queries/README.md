# A query of a model that the app answers itself

`forms.rb` holds 24 shops for `verification/constant_elements/shop_groups.rb`: each replaces a part of what a query runs (a class method of the model, `instantiate` and `allocate`, the rows of a result, a relation's class, a module of Active Record's) and asks 21 queries what they give. The app needs the table `zslots` of `times_beside_times/README.md` with a row in it.

At 788cf7e72, 16 shops ran. One gives wrong types: `def self.relation` on the model, a private method of Active Record's from which every query starts; de6af57c8 gives the same wrong types there. The control keeps its types.

`relation.rb` writes that `relation` in ten other ways (`class << self`, a private def, a definer, an extend, a concern, the superclass, one that calls super, a delegate, an alias, one that runs late). At a9269cd7f none of the queries has a wrong type in any of them, nor with `def self.relation`, and the control keeps its types.
