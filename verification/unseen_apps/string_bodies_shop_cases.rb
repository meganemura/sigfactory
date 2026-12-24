# frozen_string_literal: true

# Code in a string that a class body runs, which StringBodies reads as a block. The app's plain text
# gives only strings to `Pack#packmark(given)`, `Pack@packvar`, and `Pack#packword`; the string does what the form says,
# and `value` is what the target holds then. In the form of bin/probe, one form a shop: ONLY names it.
heredoc = lambda do |code, names = "%i[one two]", name: "PackForm", above: ""|
  "class #{name}#{above}\n  #{names}.each do |field|\n    class_eval <<~CODE, __FILE__, __LINE__ + 1\n#{code.lines.map { "      #{_1}" }.join}    CODE\n  end\nend\n"
end
PACK = <<~RUBY
  class Pack
    def self.kept = new.tap { |pack| pack.packmark("a") }
    def initialize = @packvar = "a"
    def packmark(given) = given.to_s
    def packword = "a"
    def read = @packvar
  %s
  end
RUBY
form = ->(code, target, value, inside: "", path: "app/models/pack_form.rb", more: {}) { [{ "app/models/pack.rb" => format(PACK, inside), path => code }.merge(more), target, value] }
one = "Pack.new.one_x"
FORMS = {
  "right" => form.(heredoc.("def \#{field}_x(pack)\n  pack\nend\n"), "Pack#packmark(given)", "\"a\""),
  "right_fixed" => form.(heredoc.("def one_x(pack)\n  pack\nend\ndef note = \"\#{field}\"\n"), "Pack#packmark(given)", "\"a\""),
  "call_fixed" => form.(heredoc.("def one_x(pack)\n  pack.packmark(1)\nend\ndef note = \"\#{field}\"\n"), "Pack#packmark(given)", "1"),
  "call_fixed_lib" => form.(heredoc.("def one_x(pack)\n  pack.packmark(1)\nend\ndef note = \"\#{field}\"\n"), "Pack#packmark(given)", "1", path: "lib/pack_form.rb"),
  "call_fixed_self" => form.("class PackNote\nend\n", "Pack#packmark(given)", "1", inside: heredoc.("def one_x\n  packmark(1)\nend\ndef note = \"\#{field}\"\n").lines[1..-2].join),
  "write_fixed" => form.("class PackNote\nend\n", "Pack#read", "1", inside: heredoc.("def one_x\n  @packvar = 1\nend\ndef note = \"\#{field}\"\n").lines[1..-2].join),
  "def_fixed_below" => form.(heredoc.("def packword\n  1\nend\ndef note = \"\#{field}\"\n", above: " < Pack"), "Pack#packword", "1"),
  "new_fixed" => form.(heredoc.("def one_x\n  PackKind.new(1)\nend\ndef note = \"\#{field}\"\n"), "PackKind#initialize(given)", "1", more: { "app/models/pack_kind.rb" => "class PackKind\n  def self.kept = new(\"a\")\n  def initialize(given) = @given = given\nend\n" }),
  "right_var" => form.(heredoc.("def \#{field}_x(pack)\n  pack\nend\n"), "Pack#read", "\"a\""),
  "right_word" => form.(heredoc.("def \#{field}_x(pack)\n  pack\nend\n"), "Pack#packword", "\"a\""),
  "call" => form.(heredoc.("def \#{field}_x(pack)\n  pack.packmark(1)\nend\n"), "Pack#packmark(given)", "1"),
  "call_known" => form.(heredoc.("def \#{field}_x\n  Pack.new.packmark(1)\nend\n"), "Pack#packmark(given)", "1"),
  "call_lib" => form.(heredoc.("def \#{field}_x(pack)\n  pack.packmark(1)\nend\n"), "Pack#packmark(given)", "1", path: "lib/pack_form.rb"),
  "call_self" => form.("class PackNote\nend\n", "Pack#packmark(given)", "1", inside: heredoc.("def \#{field}_x\n  packmark(1)\nend\n").lines[1..-2].join),
  "write" => form.("class PackNote\nend\n", "Pack#read", "1", inside: heredoc.("def \#{field}_x\n  @packvar = 1\nend\n").lines[1..-2].join),
  "write_name" => form.("class PackNote\nend\n", "Pack#read", "1", inside: heredoc.("def \#{field}=(value)\n  @\#{field} = value\nend\n", "%i[packvar packtwo]").lines[1..-2].join),
  "write_set" => form.(heredoc.("def \#{field}_x(pack)\n  pack.instance_variable_set(:@packvar, 1)\nend\n"), "Pack#read", "1"),
  "write_below" => form.(heredoc.("def \#{field}_x\n  @packvar = 1\nend\n", above: " < Pack"), "Pack#read", "1"),
  "def" => form.("class PackNote\nend\n", "Pack#packword", "1", inside: "  def self.words = [:word]\n#{heredoc.("def pack\#{field}\n  1\nend\n", "words").lines[1..-2].join}"),
  "def_plain" => form.("class PackNote\nend\n", "Pack#packword", "1", inside: heredoc.("def packword\n  1\nend\ndef \#{field}_x\n  2\nend\n").lines[1..-2].join),
  "def_other" => form.(heredoc.("def \#{field}_x\n  Pack.define_method(:packword) { 1 }\nend\n"), "Pack#packword", "1"),
  "def_send" => form.(heredoc.("def \#{field}_x\n  Pack.define_\#{field}(:packword) { 1 }\nend\n", "%i[method]"), "Pack#packword", "1"),
  "def_prepended" => form.(heredoc.("def pack\#{field}\n  1\nend\n", "%i[word]").sub("class PackForm", "module PackForm") + "Pack.prepend(PackForm)\n", "Pack#packword", "1", more: { "config/initializers/late.rb" => "Rails.application.config.to_prepare { PackForm }\n" }),
  "super" => form.(heredoc.("def packmark(given)\n  super(1)\nend\ndef \#{field}_x\n  2\nend\n", above: " < Pack"), "Pack#packmark(given)", "1"),
  "gives_name" => form.(heredoc.("def \#{field}_x(pack, given)\n  pack.\#{field}(given)\nend\n", "%i[packmark]"), "Pack#packmark(given)", "1"),
  "list" => form.("class PackNote\nend\n", "Pack#read", "1", inside: heredoc.("def \#{field}_x\n  [1].each { |each| @packvar = each }\nend\n").lines[1..-2].join)
}.freeze
only = ENV.fetch("ONLY", "right")
files, target, value = FORMS.fetch(only)
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => files }.freeze
CASES = [["#{only}", nil, value, target]].freeze
