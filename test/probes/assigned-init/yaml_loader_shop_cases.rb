# YAML builds an object of an app's class from data, with whatever the data
# holds in its variables, through the tree that `parse` gives and through a tag
# in a configuration file, which Rails reads with a loader that builds any.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/crates.yml" => "shared:\n  first: !ruby/object:Crate\n    mark: one\n",
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @mark = 1\n  end\n\n  def mark = @mark\n\n  def self.start = Rails.application.config_for(:crates)[:first]\nend\n"
  }
}.freeze
CASES = [
  ["an object a tag in a configuration file names", nil, "\"one\"", "Crate#mark"],
  ["the variable of that object", nil, "\"one\"", "Crate@mark"]
].freeze
