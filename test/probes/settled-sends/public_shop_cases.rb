# frozen_string_literal: true

# A private method that something makes public, in a file apart from the app's
# own. Such a line opens the private methods of every class, so these forms
# have a copy of their own, and it has no control.
crate = ->(name) { "class #{name}\n  def one = held_#{name.downcase}(1)\n\n  private\n\n  def held_#{name.downcase}(item) = @kept = item\nend\n" }
SHOP = {
  "write" => {
    "app/models/shown.rb" => crate.("Shown"),
    "app/models/bared.rb" => crate.("Bared"),
    "bin/crate" => "#!/usr/bin/env ruby\nclass Shown\n  public(*[[:held, :shown].join(\"_\")])\nend\nShown.new.held_shown(:odd)\n",
    "lib/tasks/crates.rake" => "class Module\n  def private(*) = nil\nend\ntask(:crates) { Bared.new.held_bared(:odd) }\n"
  }
}.freeze
CASES = [
  ["SP1 a computed name made public in a script", nil, ":odd", "Shown#held_shown(item)"],
  ["SP2 a private that does nothing", nil, ":odd", "Bared#held_bared(item)"]
].freeze
