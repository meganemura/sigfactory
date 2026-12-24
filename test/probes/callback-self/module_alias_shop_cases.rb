# frozen_string_literal: true

# A def that the module gets a copy of under the name of its alias.
WAYS = {
  "alias" => ["  alias far_a handed_a\n  module_function :far_a\n", ""],
  "alias_method" => ["  alias_method :far_b, :handed_b\n  module_function \"far_b\"\n", ""],
  "an alias of an alias" => ["  alias near_c handed_c\n  alias far_c near_c\n  module_function :far_c\n", ""],
  "an alias in another file" => ["  module_function :far_d\n", "module HelpD\n  alias far_d handed_d\nend\n"],
  "alias_method in a class_eval" => ["", "HelpE.module_eval do\n  alias_method :far_e, :handed_e\n  module_function :far_e\nend\n"]
}.freeze
SHOP = {
  "write" => WAYS.values.zip("a"..).flat_map do |(inside, apart), way|
    upper = way.upcase
    helper = "module Help#{upper}\n  def handed_#{way} = Read#{upper}.new(self)\n#{inside}end\n"
    # The module of the alias that stands apart loads it first.
    helper = "module Help#{upper}\n  def handed_#{way} = Read#{upper}.new(self)\nend\n#{apart}module Help#{upper}\n#{inside}end\n" unless apart.empty?
    [["app/models/read_#{way}.rb", "class Read#{upper}\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n"],
     ["app/helpers/help_#{way}.rb", helper]]
  end.to_h
}.freeze
CASES = WAYS.keys.zip("A"..).map { |name, way| [name, nil, "module Help#{way}; end; Help#{way}", "Read#{way}#initialize(item)"] }.freeze
