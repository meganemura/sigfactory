# frozen_string_literal: true

# The path that the call reads is no longer the one that the local was given,
# and only the changed one names the file with the definition.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/moved_crate.rb" => "class MovedCrate\n  def title = \"a\"\n  def self.read\n    path = \"config/moved.yml\"\n    path << \".erb\"\n    ERB.new(File.read(path)).result\n  end\nend\n",
    "config/moved.yml" => "a: 1\n",
    "config/moved.yml.erb" => "<% MovedCrate.define_method(\"ti\" + \"tle\") { 1 } %>\n"
  }
}.freeze
CASES = [["after a template whose path grew", nil, "1", "MovedCrate#title"]].freeze
