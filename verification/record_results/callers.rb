# frozen_string_literal: true

# Callers of a method that ends in a hash with its keys written out, which use
# the hash only as the paper rule allows (`h[:a]`, `h.fetch(:a)`, `h.dig(:a)`,
# `**h`, `key?`, `size`, `empty?`, a test). Every caller runs to its end in
# Ruby. It is checked with the method written `untyped` and with the record
# that the rule writes, and a line is printed when
#
#   refused   the record alone refuses the caller, though it runs
#   lost      a planted mistake (`nme`) after the caller's value is not found
#   wrong     the type at the plant does not hold the value Ruby has there,
#             and the type with `untyped` is another one
#
#   CHECKERS="scarp steep" ruby callers.rb FOLDER [NAME]      in sigfactory's bundle
require "fileutils"
require "open3"
require "rbs"

# Each group: the def, the type the rule writes for it, and callers. The value
# of a caller is what its last line gives.
GROUPS = {
  "all there" => ["{ id: 1, name: \"ab\" }", "{ id: Integer, name: String }", {
    "read" => "row[:name]", "fetch" => "row.fetch(:name)", "dig" => "row.dig(:name)", "by a local" => "h = row\nh[:id]\nh[:name]",
    "fetch with a default" => "row.fetch(:name, 1)", "fetch with a block" => "row.fetch(:name) { 1 }", "fetch with its key" => "row.fetch(:name) { |key| key }",
    "a quoted key" => "row[:\"name\"]", "a key with %s" => "row[%s(name)]", "an explicit self" => "self.row[:name]", "in a block" => "[1].map { row[:name] }.first",
    "key?" => "row.key?(:name)", "size" => "row.size", "empty?" => "row.empty?", "a test" => "row ? 1 : \"ab\"", "not" => "!row",
    "a splat into a hash" => "{ **row }[:name]", "a splat with a key after" => "{ **row, name: 1 }[:name]", "a splat with a key before" => "{ name: 1, **row }[:name]", "two splats" => "{ **row, **{ name: 2.5 } }[:name]",
    "a splat with a new key" => "{ **row, more: 2.5 }[:more]", "a splat, the read of another" => "{ **row, more: 2.5 }[:name]", "a splat into keywords" => "takes(**row)", "a splat into a rest" => "rest(**row)[:name]", "a splat into a rest and a key" => "one_key(**row)",
    "a splat into a positional" => "given(**row)[:name]", "a splat into an optional" => "maybe_given(**row)[:name]", "a splat with a key over it" => "takes(**row, name: \"cd\")", "a splat into new" => "Row.new(**row).name", "a splat into Data" => "Pair.new(**row).name",
    "a splat into format" => "format(\"%<name>s\", **row)", "a splat by send" => "send(:takes, **row)", "a splat into a block" => "yields(**row) { |id:, name:| name }", "a splat into a lambda" => "->(id:, name:) { name }.call(**row)", "a splat into super" => "Sub.new.show",
    "an untyped key" => "row[key]", "a key in a local" => "key = :name\nrow[key]", "a read in a string" => "\"\#{row[:name]}\"", "a safe read" => "row&.[](:name)", "a safe fetch" => "row&.fetch(:name)", "compared" => "row[:id] == row[:name]", "a case on it" => "case row[:name]\nwhen String then 1\nelse \"cd\"\nend"
  }],
  "a value that can be nil" => ["{ id: 1, name: maybe }", "{ id: Integer, name: String? }", {
    "tested by if" => "h = row\nif h[:name]\n  h[:name].upcase\nend", "tested by if, on the call" => "row[:name].upcase if row[:name]", "tested by &&" => "h = row\nh[:name] && h[:name].upcase", "a ternary" => "h = row\nh[:name] ? h[:name].upcase : \"\"", "a guard" => "h = row\nreturn \"\" unless h[:name]\nh[:name].upcase", "a guard by nil?" => "h = row\nreturn \"\" if h[:name].nil?\nh[:name].upcase",
    "a raise" => "h = row\nraise \"no\" unless h[:name]\nh[:name].upcase", "tested by fetch" => "h = row\nh.fetch(:name).upcase if h.fetch(:name)", "tested by dig" => "h = row\nh.dig(:name).upcase if h.dig(:name)", "read by [], tested by key?" => "h = row\nh[:name].upcase if h.key?(:name)", "a safe call" => "row[:name]&.upcase", "a local in the test" => "if (name = row[:name])\n  name.upcase\nend", "or" => "(row[:name] || \"cd\").upcase", "is_a?" => "h = row\nh[:name].upcase if h[:name].is_a?(String)", "case" => "h = row\ncase h[:name]\nwhen String then h[:name].upcase\nend", "in a string" => "h = row\n\"\#{h[:name].upcase}\" if h[:name]", "a splat of it" => "h = { **row }\nh[:name].upcase if h[:name]", "the and of two" => "h = row\nif h[:id] && h[:name]\n  h[:name].upcase\nend", "size" => "h = row\nh[:name] ? h[:name].size + 1 : 0", "unless else" => "h = row\nunless h[:name]\n  \"\"\nelse\n  h[:name].upcase\nend", "in a block" => "h = row\nif h[:name]\n  [1].map { h[:name].upcase }\nend"
  }],
  "two exits, a value or nil" => ["flag ? { id: 1, name: \"ab\" } : { id: 2, name: nil }", "{ id: Integer, name: String? }", { "read" => "row[:name]", "or" => "(row[:name] || \"cd\").upcase", "the other" => "row[:id] + 1" }],
  "two exits, a union of records" => ["flag ? { id: 1, name: \"ab\" } : { id: 2, name: nil }", "{ id: Integer, name: String } | { id: Integer, name: nil }", { "read" => "row[:name]", "or" => "(row[:name] || \"cd\").upcase", "the other" => "row[:id] + 1", "fetch" => "row.fetch(:id)", "dig" => "row.dig(:id)", "a splat" => "{ **row }[:id]", "a splat into keywords" => "takes_maybe(**row)", "size" => "row.size" }],
  "two exits, two types" => ["flag ? { id: 1 } : { id: \"ab\" }", "{ id: Integer } | { id: String }", { "read" => "row[:id]", "to_s" => "row[:id].to_s", "fetch" => "row.fetch(:id)", "a splat" => "{ **row }[:id]" }],
  "another order" => ["flag ? { id: 1, name: \"ab\" } : { name: \"cd\", id: 2 }", "{ id: Integer, name: String }", { "read" => "row[:name]" }],
  "nil or a record" => ["flag ? { id: 1, name: \"ab\" } : nil", "{ id: Integer, name: String }?", { "tested" => "h = row\nh[:name] if h", "tested, on the call" => "row[:name] if row", "a safe read" => "row&.fetch(:name)", "a guard" => "h = row\nreturn \"\" unless h\nh[:name]", "a safe []" => "row&.[](:name)", "a splat of nil" => "{ **row }[:name]", "or an empty hash" => "h = row\n(h ? h[:id] : 0) + 1" }],
  "one untyped value" => ["{ id: 1, name: any }", "{ id: Integer, name: untyped }", { "read" => "row[:name]", "its call" => "row[:name].upcase", "the other" => "row[:id]", "a splat" => "takes(**row)" }],
  "the same key twice" => ["{ id: 1, id: \"ab\" }", "{ id: String }", { "read" => "row[:id]" }],
  "the same key twice, once in quotes" => ["{ \"id\": 1, id: \"ab\" }", "{ id: String }", { "read" => "row[:id]" }],
  "short keys" => ["id = 1\nname = \"ab\"\n{ id:, name: }", "{ id: Integer, name: String }", { "read" => "row[:name]", "the other" => "row[:id]" }],
  "odd keys" => ["{ \"data-id\": 1, if: \"ab\", nil: 2.5, a?: :b, \"a b\": nil, self: 3, type: \"cd\", class: 1.5 }", "{ :\"data-id\" => Integer, if: String, nil: Float, :a? => Symbol, :\"a b\" => nil, self: Integer, type: String, class: Float }", { "a dash" => "row[:\"data-id\"]", "if" => "row[:if]", "nil" => "row[:nil]", "a question" => "row[:a?]", "a space" => "row[:\"a b\"]", "self" => "row[:self]", "type" => "row[:type]", "class" => "row[:class]" }],
  "a list in it" => ["{ tags: [\"ab\"], more: { x: 1 } }", "{ tags: Array[String], more: Hash[Symbol, Integer] }", { "read" => "row[:tags]", "dig" => "row.dig(:tags, 0)", "dig a hash" => "row.dig(:more, :x)", "its first" => "row[:tags].first", "a push" => "h = row\nh[:tags].push(1)\nh[:tags].last", "a push, read by dig" => "h = row\nh[:tags].push(1)\nh.dig(:tags, 1)", "a new key" => "h = row\nh[:more][:y] = \"cd\"\nh[:more][:y]", "a push of a String" => "h = row\nh[:tags].push(\"cd\")\nh[:tags].last" }],
  "a record in it" => ["{ id: 1, more: { x: 1, y: \"ab\" } }", "{ id: Integer, more: { x: Integer, y: String } }", { "read" => "row[:more][:y]", "dig" => "row.dig(:more, :y)", "a write" => "h = row\nh[:more][:y] = 1\nh[:more][:y]", "a new key" => "h = row\nh[:more][:z] = 2.5\nh[:more][:z]", "a delete" => "h = row\nh[:more].delete(:y)\nh[:more][:y]", "a local" => "m = row[:more]\nm[:x]" }]
}.freeze
HELPERS = <<~R
  Pair = Data.define(:id, :name)
  class Row
    attr_reader :name
    def initialize(id:, name:) = @name = name
  end
  class Base
    def show(id:, name:) = name
  end
  class Desk
    def maybe = "ab"
    def any = "ab"
    def flag = true
    def key = :name
    def takes(id:, name:) = name
    def takes_maybe(id:, name:) = name
    def one_key(id:, **more) = more[:name]
    def rest(**more) = more
    def given(more) = more
    def maybe_given(more = nil) = more
    def yields(**more) = yield(**more)
R
HELPER_SIG = <<~R
  class Pair < Data
    attr_reader id: Integer
    attr_reader name: String
    def self.new: (id: Integer, name: String) -> instance
  end
  class Row
    @name: String
    attr_reader name: String
    def initialize: (id: Integer, name: String) -> void
  end
  class Base
    def show: (id: Integer, name: String) -> String
  end
  class Sub < Base
    def desk: () -> Desk0
    def show: () -> String
  end
  class Desk
    def maybe: () -> String?
    def any: () -> untyped
    def flag: () -> bool
    def key: () -> untyped
    def takes: (id: Integer, name: String) -> String
    def takes_maybe: (id: Integer, name: String?) -> String?
    def one_key: (id: Integer, **untyped) -> untyped
    def rest: (**untyped) -> Hash[Symbol, untyped]
    def given: (untyped) -> untyped
    def maybe_given: (?untyped) -> untyped
    def yields: (**untyped) { (**untyped) -> untyped } -> untyped
  end
R
def indent(text, by) = text.gsub(/^(?=.)/, " " * by)
def code(plant)
  desks = GROUPS.each_value.with_index.map do |(body, _, callers), g|
    calls = callers.each_value.with_index.map { |text, i| lines = text.lines; plant ? "  def go_#{i}\n    x = begin\n#{indent(lines.join, 6).chomp}\n    end\n    x.nme_#{i}\n  end\n" : "  def go_#{i}\n#{indent(text, 4)}\n  end\n" }.join
    "class Desk#{g} < Desk\n  def row\n#{indent(body, 4)}\n  end\n#{calls}end\n"
  end
  "#{HELPERS}end\n#{desks.join}class Sub < Base\n  def desk = Desk0.new\n  def show = super(**desk.row)\nend\n"
end
def signatures(record) = HELPER_SIG + GROUPS.each_value.with_index.map { |(_, type, callers), g| "class Desk#{g} < Desk\n  def row: () -> #{record ? "(#{type})" : "untyped"}\n#{callers.size.times.map { "  def go_#{_1}: () -> untyped\n" }.join}end\n" }.join

root = File.expand_path(ARGV.fetch(0))
%w[lib sig].each { FileUtils.mkdir_p(File.join(root, _1)) }
File.write(File.join(root, "Steepfile"), "target(:lib) { signature \"sig\"; check \"lib\"; configure_code_diagnostics(Steep::Diagnostic::Ruby.default) }\n")
eval(code(false)) # rubocop:disable Security/Eval
values = GROUPS.flat_map.with_index { |(group, (_, _, callers)), g| callers.keys.each_with_index.map { |name, i| ["#{group}: #{name}", Object.const_get("Desk#{g}").new.public_send("go_#{i}")] } }.to_h

ENV.fetch("CHECKERS", "scarp steep").split.each do |checker|
  said = [false, true].product([false, true]).to_h do |record, plant|
    text = code(plant)
    File.write(File.join(root, "lib/desk.rb"), text)
    File.write(File.join(root, "sig/desk.rbs"), signatures(record))
    place = nil
    places = text.lines.map { |line| line =~ /^class Desk(\d*)/ ? (place = [$1.to_i, nil]) : (place = [place&.first, $1.to_i] if line =~ /def go_(\d+)/); line.match?(/^    end|^  end/) ? place : place }
    output, = Open3.capture2e("bundle", "exec", checker, "check", chdir: root)
    abort output if output !~ /problem|No type error/i || output =~ %r{sig/desk\.rbs:}
    [[record, plant], output.scan(%r{lib/desk\.rb:(\d+):\d+: \[\w+\] (.*)}).map { |line, words| [places[line.to_i - 1], words] }]
  end
  counts = Hash.new(0)
  puts "#{checker}: #{values.size} callers"
  GROUPS.each_with_index do |(group, (_, _, callers)), g|
    (said[[true, false]].select { _1 == [[g, nil], _2] || (_1.first == g && _1.last.nil?) } - said[[false, false]]).each { |_, words| puts "  body      #{group}: #{words}" }
    callers.keys.each_with_index do |name, i|
      next if ARGV[1] && !"#{group}: #{name}".include?(ARGV[1])

      mine = ->(record, plant) { said[[record, plant]].select { _1.first == [g, i] }.map(&:last) }
      (mine[true, false] - mine[false, false]).each { counts[:refused] += 1; puts "  refused   #{group}: #{name}: #{_1}" }
      planted = mine[true, true].find { _1.include?("nme_#{i}`") }
      before = mine[false, true].find { _1.include?("nme_#{i}`") }
      value = values["#{group}: #{name}"]
      if planted.nil?
        counts[:untyped] += 1
        puts "  lost      #{group}: #{name} (#{value.inspect})" if ENV["LOST"]
        next
      end
      next counts[:the_same_without] += 1 if before == planted

      type = planted[/Type `(.*)` does not have/, 1]
      holds = begin
        RBS::Test::TypeCheck.new(self_class: Object, builder: BUILDER, sample_size: nil, unchecked_classes: [], instance_class: Object, class_class: Class).value(value, RBS::Parser.parse_type(type, require_eof: true))
      rescue StandardError => e
        "cannot tell (#{e.message[0, 60]})"
      end
      counts[:typed] += 1
      puts "  #{holds == true ? "ok       " : "wrong    "} #{group}: #{name}: #{type} for #{value.inspect}, #{before ? before[/Type `(.*)` does not have/, 1] : "untyped"} without#{" #{holds}" if holds.is_a?(String)}" if holds != true || ENV["ALL"]
    end
  end
  puts "  #{counts}"
end
BEGIN {
  require "rbs"
  require "rbs/test"
  BUILDER = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
}
