# frozen_string_literal: true

# The second file defines a method, which only the first one names.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/nested_crate.rb" => "class NestedCrate\n  def title = \"a\"\n  def self.read = ERB.new(File.read(Rails.root.join(\"config/nested.yml\"))).result\nend\n",
    "config/nested.yml" => "<% path = Rails.env.test? ? nil : 1 %>\n<%\n  own = if ENV[\"HOSTED\"]\n    File.join(__dir__, \"nested.hosted.yml\")\n  else\n    File.join(__dir__, \"nested.own.yml\")\n  end\n%>\n<%= ERB.new(File.read(own)).result %>\n",
    "config/nested.own.yml" => "name: <%= NestedCrate.define_method(:title) { 1 } %>\n"
  }
}.freeze
CASES = [["after a template that runs one that defines", nil, "1", "NestedCrate#title"]].freeze
