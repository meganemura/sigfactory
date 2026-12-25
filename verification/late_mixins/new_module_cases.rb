# frozen_string_literal: true

# A module with no name that gives a class a method of its own, beside the forms of test/probes/new-modules: made or filled in another way,
# or mixed in through another call. `Small.size` is 1 by its superclass until then.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec bin/probe --checker scarp new_module_cases.rb
late = "def size = \"late\""
made = "Module.new { #{late} }"
rows = {
  "right" => "1", "right_objects" => "Small.include(#{made})",
  "block_parameter" => "Small.extend(Module.new { |one| one.define_method(:size) { \"late\" } })",
  "block_handed" => "body = proc { #{late} }\nSmall.extend(Module.new(&body))",
  "string" => "Small.extend(Module.new { class_eval(\"def size = 'late'\") })",
  "string_after" => "one = Module.new\none.class_eval(\"def size = 'late'\")\nSmall.extend(one)",
  "eval_block" => "one = Module.new\none.module_eval { #{late} }\nSmall.extend(one)",
  "eval_chained" => "Small.extend(Module.new.tap { |one| one.module_eval { #{late} } })",
  "define_after" => "one = Module.new\none.define_method(:size) { \"late\" }\nSmall.extend(one)",
  "define_chained" => "Small.extend(Module.new.tap { |one| one.define_method(:size) { \"late\" } })",
  "alias_in" => "Small.extend(Module.new { def other = \"late\"\nalias size other })",
  "alias_method_in" => "Small.extend(Module.new { def other = \"late\"\nalias_method :size, :other })",
  "attribute_in" => "Small.extend(Module.new { attr_reader :size })",
  "conditional_in" => "Small.extend(Module.new { #{late} if true })",
  "module_class" => "class Kind < Module\n  def initialize = (super; define_method(:size) { \"late\" })\nend\nSmall.extend(Kind.new)",
  "module_class_new" => "Kind = Class.new(Module) { def initialize = (super; define_method(:size) { \"late\" }) }\nSmall.extend(Kind.new)",
  "module_class_block" => "class Kind < Module\nend\nSmall.extend(Kind.new { #{late} })",
  "nested" => "Small.extend(Module.new { include(#{made}) })",
  "hook" => "Small.include(Module.new { def self.included(one) = one.extend(#{made}) })",
  "hook_define" => "Small.include(Module.new { def self.included(one) = one.define_singleton_method(:size) { \"late\" } })",
  "hook_const" => "Small.include(Module.new { def self.included(one) = one.extend(self::Own)\nconst_set(:Own, #{made}) })",
  "parentheses" => "Small.extend((#{made}))", "top_module" => "Small.extend(::#{made})", "splat" => "Small.extend(*[#{made}])",
  "each" => "[#{made}].each { |one| Small.extend(one) }", "ternary" => "Small.extend(true ? #{made} : Kernel)", "tapped" => "Small.extend(#{made}.tap { 1 })", "frozen" => "Small.extend(#{made}.freeze)", "dup" => "Small.extend(#{made}.dup)", "clone" => "one = #{made}\nSmall.extend(one.clone)",
  "public_send" => "Small.public_send(:extend, #{made})", "method_call" => "Small.method(:extend).call(#{made})", "method_to_proc" => "[#{made}].each(&Small.method(:extend))", "safe" => "Small&.extend(#{made})",
  "bind_call" => "Kernel.instance_method(:extend).bind_call(Small, #{made})", "instance_eval" => "Small.instance_eval { extend(#{made}) }", "class_eval" => "Small.class_eval { extend(#{made}) }", "class_exec" => "Small.class_exec(#{made}) { |one| extend(one) }",
  "singleton_eval" => "Small.singleton_class.class_eval { include(#{made}) }", "singleton_open" => "class << Small\n  include(#{made})\nend", "singleton_prepend" => "class << Small\n  prepend(#{made})\nend",
  "singleton_local" => "own = Small.singleton_class\nown.include(#{made})", "singleton_block" => "Small.singleton_class.then { |own| own.include(#{made}) }", "singleton_twice" => "Small.singleton_class.singleton_class.include(#{made})\nSmall.singleton_class.include(Kernel)",
  "in_a_list" => "[Small].each { |one| one.extend(#{made}) }", "in_a_list_singleton" => "[Small].each { |one| one.singleton_class.include(#{made}) }", "found" => "Object.const_get(:Small).extend(#{made})", "renamed" => "Tiny = Small\nTiny.extend(#{made})", "renamed_singleton" => "Tiny = Small\nTiny.singleton_class.include(#{made})",
  "hash" => "MODS = { a: #{made} }\nSmall.extend(MODS[:a])", "global" => "$late = #{made}\nSmall.extend($late)", "or_write" => "late = nil\nlate ||= #{made}\nSmall.extend(late)", "method_value" => "def late_module = #{made}\nSmall.extend(late_module)", "lambda" => "late = -> { #{made} }\nSmall.extend(late.call)",
  "do_block" => "Small.extend(Module.new do\n  #{late}\nend)", "numbered" => "Small.extend(Module.new { _1.define_method(:size) { \"late\" } })", "class_new" => "Other = Class.new(Base) { def self.size = \"late\" }\nSmall.define_singleton_method(:size) { Other.size }",
  "superclass" => "Base.extend(#{made})\nBase.singleton_class.remove_method(:size)", "base_prepend" => "Base.singleton_class.prepend(#{made})", "class_prepend" => "Class.prepend(#{made})\nBase.singleton_class.remove_method(:size)", "import" => "Small.extend(Module.new { extend(self)\n#{late} })", "module_function" => "Small.extend(Module.new { module_function\n#{late} }.tap { |one| one.send(:public, :size) })"
}
CASES = rows.map do |name, line|
  [name, "class Base\n  def self.size = 1\nend\nclass Small < Base\nend\n#{line}\nclass Use\n  def go = Small.size\nend\n", "Use.new.go", "Use#go"]
end
