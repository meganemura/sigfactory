# frozen_string_literal: true

# A module of the app that one class of the app holds, and a class or module
# of Ruby's own that an initializer gives it too. The facts list the second
# apart from the app's classes.
m = "module %s\n  def told = title\nend\n"
c = ->(name, mod, how = "include") { "class #{name}\n  #{how} #{mod}\n  def title = 1\nend\n" }
SHOP = { "write" => {
  "app/models/concerns/stamped.rb" => m % "Stamped", "app/models/card.rb" => c.("Card", "Stamped"),
  "app/models/concerns/sealed.rb" => m % "Sealed", "app/models/seal_card.rb" => c.("SealCard", "Sealed"),
  "app/models/concerns/kept.rb" => m % "Kept", "app/models/kept_card.rb" => c.("KeptCard", "Kept"),
  "app/models/concerns/bound.rb" => m % "Bound", "app/models/bound_card.rb" => c.("BoundCard", "Bound"),
  "app/models/concerns/alone.rb" => m % "Alone", "app/models/alone_card.rb" => c.("AloneCard", "Alone"),
  "app/models/concerns/worn.rb" => "module Worn\n  def told = persisted?\nend\n", "app/models/worn_coupon.rb" => "class WornCoupon < ApplicationRecord\n  self.table_name = 'coupons'\n  include Worn\nend\n",
  "app/models/concerns/held.rb" => "module Held\n  extend ActiveSupport::Concern\n  def told = title\nend\n", "app/models/held_card.rb" => c.("HeldCard", "Held"),
  "app/models/concerns/deep.rb" => m % "Deep", "app/models/concerns/outer.rb" => "module Outer\n  include Deep\nend\n", "app/models/deep_card.rb" => c.("DeepCard", "Deep"),
  "app/models/concerns/late.rb" => (m % "Late").sub("told", "late_told"), "app/models/late_card.rb" => c.("LateCard", "Late"), "app/models/leaf.rb" => "class Leaf\n  def title = 's'\n  def self.turn = class_eval('include Late')\nend\n",
  "app/models/concerns/raked.rb" => (m % "Raked").sub("told", "raked_told"), "app/models/raked_card.rb" => c.("RakedCard", "Raked"), "lib/tasks/leaf.rake" => "class RakeLeaf\n  prepend Raked\n  def title = 's'\nend\n",
  "app/models/concerns/hooked.rb" => "module Hooked\n  extend ActiveSupport::Concern\n  included do\n    Ledger.note(label)\n  end\nend\n",
  "app/models/ledger.rb" => "class Ledger\n  def self.note(word) = keep(word)\n  def self.keep(word) = [word, 1].size\n  private_class_method :keep\nend\n",
  "app/models/hooked_card.rb" => "class HookedCard\n  def self.label = 1\n  include Hooked\nend\n",
  "config/initializers/stamped_set.rb" => <<~RB
    Rails.application.config.to_prepare do
      Set.class_eval { def title = "s" }
      Set.class_eval { def persisted? = "s" }
      Set.include(Stamped)
      Set.prepend(Sealed)
      def Random.title = "s"
      Random.extend(Kept)
      Comparable.module_eval { def title = "s" }
      Comparable.include(Bound)
      Set.include(Worn)
      Set.include(Held)
      Set.include(Outer)
      def Set.label = "s"
      Set.include(Hooked)
    end
  RB
} }
CASES = [["include", nil, "'s'", "Stamped#told"], ["prepend", nil, "'s'", "Sealed#told"], ["extend", nil, "'s'", "Kept#told"], ["module", nil, "'s'", "Bound#told"],
  ["control", nil, "1", "Alone#told"], ["model", nil, "'s'", "Worn#told"], ["concern", nil, "'s'", "Held#told"], ["late text", nil, "'s'", "Late#late_told"], ["rake", nil, "'s'", "Raked#raked_told"], ["hook", nil, "'s'", "Ledger#self.note(word)"], ["hook kept", nil, "'s'", "Ledger#self.keep(word)"],
  ["through", nil, "'s'", "Deep#told"]]
