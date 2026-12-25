# frozen_string_literal: true

# `found = Customer.find(key)` in a class of each form's own, all in one booted copy of the shop. Rails runs `go` with the id of a
# customer and with a list of two, and every argument and result of the forms' methods is held against the type that sigfactory wrote.
# "WRONG" is a type that lacks the class of a value. "right" and "right_test" must be typed: where they are not, a form of the group holds
# the others, so run it apart.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby run.rb CHECKOUT [FORM...]  (ALL=1 prints every row)
checkout, *names = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

WIPE = "class Wiper\n  attr_accessor :one\n  def wipe(one) = one.sure = nil\n  def clear = one.sure = nil\nend\n"
STALE = ->(line, more = "") { "attr_accessor :sure\ndef initialize = @sure = 1\ndef go(key)\n  found = Customer.find(key) if @sure\n  #{line}\n  found.name if @sure\n  found\nend\n#{more}" }
GO = ->(line, more = "") { "def go(key)\n  #{line}\nend\n#{more}" }
FORMS = {
  "right" => GO.("found = Customer.find(key)\n  found.name\n  found"),
  "right_test" => STALE.("1"),
  "asks_nothing" => GO.("found = Customer.find(key)\n  found"),
  # Another object, or a block kept in a local, clears the variable that the first test counted on.
  "stale_by_other" => STALE.("Wiper.new.wipe(self)"),
  "stale_by_board" => STALE.("@board.clear", "def with_board\n  @board = Wiper.new\n  @board.one = self\n  self\nend"),
  "stale_by_lambda" => "attr_accessor :sure\ndef initialize = @sure = 1\ndef go(key)\n  wipe = -> { @sure = nil }\n  found = Customer.find(key) if @sure\n  wipe.call\n  found.name if @sure\n  found\nend",
  "stale_by_short_call" => "attr_accessor :sure\ndef initialize = @sure = 1\ndef go(key)\n  wipe = -> { @sure = nil }\n  found = Customer.find(key) if @sure\n  wipe.()\n  found.name if @sure\n  found\nend",
  "stale_by_block" => STALE.("[1].each { @sure = nil }"),
  "stale_by_tap" => STALE.("tap { |one| one.sure = nil }"),
  "stale_by_itself" => STALE.("itself.sure = nil"),
  "stale_by_writer" => STALE.("self.sure = nil"),
  "stale_by_writers" => STALE.("self.sure, other = nil, 1"),
  "stale_by_and_write" => STALE.("self.sure &&= nil"),
  "stale_by_argument" => STALE.("[1].push(wipe_it)", "def wipe_it = @sure = nil"),
  "stale_by_name" => STALE.("[:wipe_it].each { |name| send(name) }", "def wipe_it = @sure = nil"),
  "stale_by_method" => STALE.("[1].each(&method(:wipe_it))", "def wipe_it(_) = @sure = nil"),
  "stale_by_kept_method" => "attr_accessor :sure\ndef initialize = @sure = 1\ndef go(key)\n  wipe = method(:wipe_it)\n  found = Customer.find(key) if @sure\n  wipe.call\n  found.name if @sure\n  found\nend\ndef wipe_it = @sure = nil",
  "stale_by_interpolation" => STALE.("\"\#{wipe_it}\"", "def wipe_it = @sure = nil"),
  "stale_by_index" => STALE.("self[1]", "def [](_) = @sure = nil"),
  "stale_by_match" => STALE.("1 in Wipes", "Wipes = Class.new { def self.===(_) = ObjectSpace.each_object(FormStaleByMatch).each { _1.sure = nil } }"),
  "stale_by_string" => STALE.("@board.to_s", "def with_board\n  @board = Wiper.new\n  @board.one = self\n  @board.define_singleton_method(:to_s) { clear.to_s }\n  self\nend"),
  # The key is not read in the rounds.
  "key_calls" => GO.("found = Customer.find(pick(key))\n  found.name\n  found", "def pick(one) = one\ndef other = pick(\"1\")"),
  "key_calls_hash" => GO.("found = Customer.find(pick(by: key))\n  found.name\n  found", "def pick(by:) = by\ndef other = pick(by: \"1\")"),
  "key_calls_kept" => GO.("found = Customer.find(pick(key))\n  found.name\n  found", "def pick(one)\n  @last = [one].first\n  @last\nend\ndef last = @last\ndef other = pick(\"1\")"),
  "key_calls_hash_kept" => GO.("found = Customer.find(pick(by: key))\n  found.name\n  found", "def pick(by:)\n  @last = [by].first\n  @last\nend\ndef last = @last\ndef other = pick(by: \"1\")"),
  "key_calls_outside" => GO.("found = Customer.find(Picker.new.pick(key))\n  found.name\n  found", "class Picker\n  def pick(one)\n    @last = [one].first\n    @last\n  end\nend\ndef other = Picker.new.pick(\"1\")"),
  "key_pushes_kept" => GO.("list = [\"1\"]\n  found = Customer.find(list.push(key).last)\n  found.name\n  list.last"),
  "key_yields" => GO.("found = Customer.find(pick(key) { |one| keep(one) })\n  found.name\n  found", "def pick(one) = yield(one)\ndef keep(one) = one\ndef other = keep(\"1\")"),
  "key_writes_variable" => GO.("found = Customer.find(@last = key)\n  found.name\n  found", "def other = @last = \"1\"\ndef last = @last"),
  "key_or_writes_variable" => GO.("found = Customer.find(@last ||= key)\n  found.name\n  found", "def last = @last\ndef fill = @last = \"1\"\ndef other\n  FormKeyOrWritesVariable.new.fill\nend"),
  "key_writes_local" => GO.("id = \"1\"\n  found = Customer.find(id = key)\n  found.name\n  id"),
  "key_writes_first" => GO.("found = Customer.find(id = key)\n  found.name\n  id"),
  "key_pushes" => GO.("list = []\n  found = Customer.find(list.push(key).last)\n  found.name\n  list"),
  "key_stores" => GO.("list = [\"1\"]\n  found = Customer.find(list[0] = key)\n  found.name\n  list.first"),
  "key_writes_attribute" => GO.("found = Customer.find(self.last = key)\n  found.name\n  found", "attr_accessor :last\ndef other = self.last = \"1\""),
  "key_makes" => GO.("found = Customer.find(FormKeyMakes::Box.new(key).one)\n  found.name\n  found", "class Box\n  attr_reader :one\n  def initialize(one) = @one = one\nend\ndef other = Box.new(\"1\").one"),
  # A local that `||=` gives a record, and a list that comes into it in another way and then grows.
  "or_right" => GO.("one = Customer.find_by(name: \"none\")\n  one ||= Customer.new\n  one.name = \"a\"\n  one"),
  "or_right_if" => GO.("one = Customer.find_by(name: \"Ada\")\n  one ||= Customer.new if key\n  one.name = \"a\" if one\n  one"),
  "or_copy" => GO.("two = [1]\n  one = nil\n  one ||= two\n  one << \"a\"\n  two"),
  "or_parameter" => "def go(key, one = [1])\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one\nend",
  "or_keyword" => "def go(key, one: [1])\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one\nend",
  "or_rest" => "def go(*one)\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one\nend",
  "or_called" => GO.("one = nil\n  one ||= mixed(key)\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one", "def mixed(key) = key.is_a?(Array) ? [1] : nil"),
  "or_called_first" => GO.("one = mixed(key)\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one", "def mixed(key) = key.is_a?(Array) ? [1] : nil"),
  "or_kept" => GO.("one = @rows if key.is_a?(Array)\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  @rows", "def initialize = @rows = [1]"),
  "or_block" => GO.("one = nil\n  [1].each { one = [1] } if key.is_a?(Array)\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_for" => GO.("one = nil\n  for one in [[1]] do 1 end\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_multiple" => GO.("one, two = [1], 2\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_nested_multiple" => GO.("(one, three), two = [[1], 3], 2\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_splat" => GO.("*one = 1\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_pattern" => GO.("{ a: [1] } => { a: one }\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_pattern_in" => GO.("one = nil\n  one ||= Customer.new\n  one << \"a\" if ({ a: [1] } in { a: one })\n  one"),
  "or_pattern_rest" => GO.("[1, 2] => [Integer, *one]\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_rescue" => GO.("one = nil\n  begin\n    raise(\"a\")\n  rescue StandardError\n    one = [1]\n  end\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_and" => GO.("one = Customer.new\n  one &&= [1]\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_operator" => GO.("one = Customer.new.orders.to_a\n  one += [1]\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_ternary" => GO.("one = nil\n  one ||= (key.is_a?(Array) ? [1] : Customer.new)\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_chain" => GO.("one = two = nil\n  one ||= two ||= [1]\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  two"),
  "or_chain_write" => GO.("two = nil\n  one = (two ||= [1])\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  two"),
  "or_through" => GO.("three = [1]\n  two = nil\n  two ||= three\n  one = nil\n  one ||= two\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  three"),
  "or_from_record" => GO.("one = Customer.find_by(name: \"none\")\n  one ||= Customer.new.then { [1] }\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_tapped" => GO.("two = nil\n  one = nil\n  one ||= Customer.new.tap { two = [1] }\n  two << \"a\"\n  two"),
  "or_relation" => GO.("one = nil\n  one ||= Customer.where(name: \"none\").to_a\n  one ||= Customer.new\n  one << \"a\" if one.is_a?(Array)\n  one"),
  "or_name_record" => GO.("one = nil\n  one ||= Customer.new\n  two = one.attributes.keys\n  two << 1\n  two"),
  "or_loop" => GO.("one = nil\n  two = nil\n  2.times do\n    two = one\n    one ||= Customer.new\n  end\n  two"),
  "or_loop_late" => GO.("one = nil\n  two = nil\n  3.times do |at|\n    two = one if one\n    one ||= Customer.new\n    one = [1] if at == 1\n  end\n  two"),
  "or_struct" => GO.("one = nil\n  one ||= Pair.new([1])\n  one.list << \"a\"\n  one.list", "Pair = Struct.new(:list)"),
  # The local leaves by the arguments that super repeats, or by the Binding.
  "super_repeats" => "def go(key, found = nil)\n  found = Customer.find(key)\n  super\n  found.name\n  found\nend\ndef other = FormSuperRepeatsBase.new.go(1, Customer.first)",
  "default_lambda" => "def go(key, found = nil, later = -> { found })\n  found = Customer.find(key)\n  keep(later.call)\n  found.name\n  found\nend\ndef keep(one) = one",
  "binding_of_block" => GO.("found = Customer.find(key)\n  hold { 1 }\n  found.name\n  found", "def hold(&block) = take(block.binding.local_variable_get(:found))\ndef take(one) = one"),
  # find of another kind.
  "extending" => GO.("found = Customer.extending(FormExtending::Finds).find(key)\n  found.name\n  found", "module Finds\n  def find(key) = [super].flatten.first\nend"),
  "extending_own" => GO.("found = Customer.extending(FormExtendingOwn::Finds).find(key)\n  found.name\n  found", "Loud = Struct.new(:name)\nmodule Finds\n  def find(_key) = Loud.new(\"a\")\nend"),
  "scoping" => GO.("found = Customer.where(name: \"Ada\").or(Customer.all).find(key)\n  found.name\n  found"),
  "own_constant" => GO.("found = Customer.find(key)\n  found.name\n  found", "Loud = Struct.new(:name)\nCustomer = Object.new.tap { |one| one.define_singleton_method(:find) { |_key| Loud.new(\"a\") } }"),
  "own_constant_class" => GO.("found = Customer.find(key)\n  found.name\n  found", "Loud = Struct.new(:name)\nCustomer = Class.new { def self.find(_key) = Loud.new(\"a\") }"),
  # Ways through the def.
  "after_and" => GO.("found = Customer.find(key)\n  @never && found.name\n  found"),
  "in_a_loop" => GO.("found = Customer.find(key)\n  while @never\n    found.name\n  end\n  found"),
  "in_a_block" => GO.("found = Customer.find(key)\n  [].each { found.name }\n  found"),
  "in_a_safe_call" => GO.("found = Customer.find(key)\n  @never&.push(found.name)\n  found"),
  "in_a_case" => GO.("found = Customer.find(key)\n  case @never\n  when 1 then found.name\n  end\n  found"),
  "in_defined" => GO.("found = Customer.find(key)\n  defined?(found.name)\n  found"),
  "in_a_format" => GO.("found = Customer.find(key)\n  \"\#{found.name if @never}\"\n  found"),
  "in_an_or_write" => GO.("found = Customer.find(key)\n  @name = 1\n  @name ||= found.name\n  found"),
  "suppressed" => GO.("found = Customer.find(key)\n  suppress(NoMethodError) { found.name }\n  found"),
  "tried" => GO.("found = Customer.find(key)\n  found.try(:name)\n  found"),
  "sent" => GO.("found = Customer.find(key)\n  found.respond_to?(:name) && found.name\n  found"),
  "handed_first" => GO.("found = Customer.find(key)\n  keep(found, found.name)\n  found", "def keep(one, _two) = one"),
  "handed_earlier" => GO.("found = Customer.find(key)\n  keep(found)\n  found.name\n  found", "def keep(one) = one"),
  "or_first" => GO.("found = Customer.find(key)\n  found || found.name\n  found"),
  "not_first" => GO.("found = Customer.find(key)\n  found.name if !found\n  found"),
  "not_not" => GO.("found = Customer.find(key)\n  return found if !!found\n  found.name\n  found"),
  "unless_it" => GO.("found = Customer.find(key)\n  unless found\n    return 1\n  end\n  found"),
  "ternary" => GO.("found = Customer.find(key)\n  key.is_a?(Array) ? found : found.name"),
  "returned_first" => GO.("found = Customer.find(key)\n  return found if key.is_a?(Array)\n  found.name\n  found")
}.freeze
names = FORMS.keys if names.empty?
names = (%w[right right_test] + names).uniq
camel = ->(name) { "Form#{name.split("_").map(&:capitalize).join}" }
Dir.mktmpdir do |dir|
  Shop.copy(dir, database: true)
  File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
  File.write("#{dir}/app/models/wiper.rb", WIPE)
  File.write("#{dir}/app/models/form_super_repeats_base.rb", "class FormSuperRepeatsBase\n  def go(key, found = nil) = found\nend\n")
  names.each { |name| File.write("#{dir}/app/models/#{camel.(name).gsub(/(?<!^)[A-Z]/) { "_#{_1}" }.downcase}.rb", "class #{camel.(name)}#{" < FormSuperRepeatsBase" if name == "super_repeats"}\n#{FORMS.fetch(name).gsub(/^(?=.)/, "  ")}\nend\n") }
  # Something has to call the methods, or their parameters have no callers to go by. The key is one that no one can type.
  File.write("#{dir}/app/models/player.rb", "require \"json\"\nclass Player\n  def all(text)\n    key = JSON.parse(text)\n#{names.map { |name| "    #{camel.(name)}.new#{".with_board" if FORMS[name].include?("def with_board")}.go(key)\n#{"    #{camel.(name)}.new.other\n" if FORMS[name].include?("def other")}" }.join}  end\nend\n")
  File.write("#{dir}/tell.rb", <<~RUBY)
    require "json"
    two = [Customer.create!(name: "Ada", email: "a@a.a"), Customer.create!(name: "Bo", email: "b@b.b")].map(&:id) rescue two = Customer.first(2).map(&:id)
    kind_of = ->(value) { value.is_a?(Array) && value.size < 9 ? ["Array", *value.map { _1.class.to_s }] : [value.class.to_s] }
    seen = Hash.new { |hash, key| hash[key] = [] }
    raised = {}
    #{names.map(&camel).inspect}.each do |name|
      kind = Object.const_get(name)
      trace = TracePoint.new(:call, :return) do |at|
        owner = at.defined_class.to_s
        next unless owner.start_with?("Form")
        if at.event == :call
          at.parameters.each { |_, one| seen["\#{owner}#\#{at.method_id}(\#{one})"] << at.binding.local_variable_get(one).class.to_s if one }
        else
          (raised[[owner, at.method_id]] ||= []) and seen["\#{owner}#\#{at.method_id}"] << (at.return_value.nil? ? "NilClass?" : at.return_value.class.to_s)
        end
      end
      [two.first, two].each do |key|
        one = kind.new
        one = one.with_board if one.respond_to?(:with_board)
        begin
          value = trace.enable(target_thread: Thread.current) { one.go(key) }
          seen["\#{name}#go!"].concat(kind_of.(value))
          seen["\#{name}#last!"] << one.last.class.to_s if one.respond_to?(:last)
        rescue StandardError => error
          raised[[name, :go]] = [error.message[0, 80]]
        end
      end
    end
    puts "SEEN " + seen.to_json
  RUBY
  env = { "BUNDLE_GEMFILE" => File.join(dir, "Gemfile"), "RUBYOPT" => nil, "RUBYLIB" => nil }
  said, err, = Bundler.with_unbundled_env { Open3.capture3(env.compact, "ruby", "bin/rails", "runner", "tell.rb", chdir: dir) }
  File.delete("#{dir}/tell.rb")
  seen = JSON.parse(said[/^SEEN (.*)$/, 1] || abort(err[0, 900]))
  status, out, err = Shop.sigfactory(dir, "rbs")
  abort "#{out}#{err}"[0, 900] unless status == 0
  found = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))
  types = found["methods"].to_h { ["#{_1["owner"].delete_prefix("::")}##{_1["name"]}", _1] }
  types.merge!(found["parameters"].to_h { ["#{_1["owner"].delete_prefix("::")}##{_1["method"]}(#{_1["parameter"]})", _1] })
  names.each do |name|
    rows = seen.select { |key, _| key.start_with?("#{camel.(name)}#", "#{camel.(name)}Base#", "#{camel.(name)}::") }
    rows.each do |key, values|
      row = types[key.delete_suffix("!")] or next
      # A return event of a raise shows nil too, so nil counts by what the caller got.
      values = values.uniq - ["NilClass?"]
      lacks = row["type"] ? values.reject { |value| row["type"].include?(value == "NilClass" ? "nil" : value) || row["type"].match?(/\A(?:::Object|::_|[A-Z]\w*\z)/) || row["type"].include?("untyped") && value != "Array" || row["type"] == "void" } : []
      say = lacks.any? ? "WRONG" : row["type"] ? "typed" : "ok   "
      puts "#{say} #{name} #{key.split(/(?=#)/, 2).last}: #{row["type"] || "untyped"} got #{values.join(", ")}#{" (#{row["reason"].to_s[0, 160]})" if name.start_with?("right") && row["type"].nil?}" if say == "WRONG" || key.end_with?("#go!") || ENV["ALL"]
    end
    puts "none  #{name}" if rows.empty?
  end
end
