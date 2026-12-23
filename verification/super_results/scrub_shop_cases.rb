# frozen_string_literal: true

# What scrub_attribute? and scrub of a PermitScrubber, and the key of a
# fragment, give where the app has a part in the body. ONLY names one form.

FORMS = {
  "control" => ["", "%w[href]", "false"],
  "a list whose include? gives an object with its own !" => ["class Odd\n  def ! = 3\nend\nclass List < Array\n  def include?(_) = Odd.new\nend\n", "List.new", "3"],
  "a list whose include? gives an object with not by alias" => ["class Odd\n  def neg = 3\n  alias ! neg\nend\nclass List < Array\n  def include?(_) = Odd.new\nend\n", "List.new", "3"],
  "an own ! on true" => ["class Odd\n  def self.go = TrueClass.define_method(:!) { 3 }\nend\nclass List < Array\nend\n", "%w[href]", "3"],
  "an own ! on every object" => ["class Odd\n  def self.go = Object.class_eval { def ! = 3 }\nend\nclass List < Array\nend\n", "%w[href]", "3"],
  "a proxy" => ["class Odd < BasicObject\n  def method_missing(*) = 3\n  def ! = 3\nend\nclass List < Array\n  def include?(_) = Odd.new\nend\n", "List.new", "3"]
}.freeze
ONLY = ENV.fetch("ONLY")
extra, list, value = FORMS.fetch(ONLY)
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => {
  "app/models/odd.rb" => extra[/^class Odd.*?^end\n/m] || "class Odd\nend\n",
  "app/models/list.rb" => extra[/^class List.*?^end\n/m] || "class List\nend\n",
  "app/models/signpost.rb" => "class Signpost < Rails::HTML::PermitScrubber\n  def initialize\n    super\n    self.attributes = #{list}\n  end\n\n  def go = scrub_attribute?(\"href\")\nend\n"
} }.freeze
CASES = [["scrub: #{ONLY}", nil, value, "Signpost#go"]].freeze
