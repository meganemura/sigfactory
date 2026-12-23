# frozen_string_literal: true

# Ways to run a private method by a name that no send takes, each of which
# hands it a Symbol where the checked code passes an Integer. SO1 is the
# control. The others each open their own class alone.
crate = ->(name, code) { "class #{name}\n  def one = held_#{name.downcase}(1)\n\n  #{code}\n\n  private\n\n  def held_#{name.downcase}(item) = @kept = item\nend\n" }
SHOP = {
  "write" => {
    "app/models/kept.rb" => crate.("Kept", ""),
    "app/models/twin.rb" => crate.("Twin", "alias_method :other_twin, [:held, :twin].join(\"_\").to_sym if false\n  def two = other_twin(:odd)"),
    "app/models/caught.rb" => crate.("Caught", "include ActiveSupport::Rescuable\n  rescue_from ArgumentError, with: [:held, :caught].join(\"_\").to_sym"),
    "app/models/counted.rb" => crate.("Counted", "def two(name) = to_enum(name, :odd).each { 1 }"),
    "app/models/paged.rb" => crate.("Paged", "def two = ERB.new(\"<% box.instance_eval { held_paged(:odd) } %>\").result_with_hash(box: self)"),
    "app/models/lined.rb" => crate.("Lined", ""),
    "app/models/shown.rb" => crate.("Shown", ""),
    "lib/tasks/crates.rake" => "class Module\n  def private(*) = nil\nend\ntask :crates do\n  `bin/rails runner 'Lined.new.send(:held_lined, :odd)'`\n  Shown.new.held_shown(:odd)\nend\n"
  }
}.freeze
CASES = [
  ["SO1 no way leads there", nil, "1", "Kept#held_kept(item)"],
  ["SO2 a second name", nil, ":odd", "Twin#held_twin(item)"],
  ["SO3 a handler of rescue_from", nil, ":odd", "Caught#held_caught(item)"],
  ["SO4 an enumerator", nil, ":odd", "Counted#held_counted(item)"],
  ["SO5 a template in a string", nil, ":odd", "Paged#held_paged(item)"],
  ["SO6 a command line", nil, ":odd", "Lined#held_lined(item)"],
  ["SO7 a private that does nothing", nil, ":odd", "Shown#held_shown(item)"]
].freeze
