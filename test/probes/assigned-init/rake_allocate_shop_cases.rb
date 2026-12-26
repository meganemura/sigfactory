# A Rake task builds a crate with allocate, which runs no initialize.
# Only a booted app has files the check leaves out, and one such place can
# hold back every class, so each case has a file of its own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "lib/tasks/crate.rake" => "task(crate: :environment) { $crate = Crate.allocate }\n"
  }
}.freeze
CASES = [
  ["a crate a Rake task allocated", nil, "nil", "Crate#size"]
].freeze
