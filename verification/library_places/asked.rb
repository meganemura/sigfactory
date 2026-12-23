# frozen_string_literal: true

# What a method of Ruby's own takes at a place, asked of Ruby itself.
#
# For each method that RBS declares on a class below, and each place of its
# positional and keyword parameters, it hands over many values, on several
# receivers, with every other argument in several states, with a block and
# without one. A value counts as taken where a call comes back, or where it
# gets as far as its block. It then compares what is taken with the type RBS
# declares there:
#
#   few    one state of the other arguments, a few receivers, a list of values
#   more   every state, and values made after what the method asked a recorder
#
# A place where `few` finds nothing outside the declared type and `more`
# does is a row that would be wrong.
#
#   bundle exec ruby asked.rb [CLASS ...]
require "bigdecimal"
require "rbs"
require "rbs/test"
require "set"
require "stringio"
require "timeout"

$VERBOSE = nil
Pair = Struct.new(:left, :right)

# Asked for a method it does not have, it writes the name down and has none.
class Recorder < BasicObject
  def initialize(names) = @names = names
  def respond_to_missing?(name, _all) = (@names << name; false)
  def method_missing(name, *)
    @names << name
    ::Kernel.raise ::NoMethodError, name.to_s
  end
  def respond_to?(name, _all = false) = (@names << name; false)
  def class = ::Object
end

# What an object that answers one conversion alone gives.
GIVES = {
  to_str: "a", to_int: 1, to_ary: [1, 2], to_hash: { a: 1 }, to_path: "a", to_proc: proc { 1 }, to_a: [1], to_s: "a", to_f: 1.5, to_i: 1, to_r: 1r, to_c: 1i, to_sym: :a, to_io: $stderr, to_regexp: /a/,
  coerce: [1, 1], begin: 0, end: 1, exclude_end?: false, first: 0, last: 1, step: 1, each: nil, call: 1, rand: 0, bytes: "a", "<=>": 0, "==": true, "===": true, "=~": 0, eql?: true, hash: 1, succ: 2, read: "a", match: nil, match?: false,
  "+": 1, "-": 1, "*": 1, "/": 1, ">": false, "<": true, ">=": true, "<=": true, divmod: [1, 0], floor: 1, ceil: 1, "%": 0, "**": 1, "!": false, "!=": false, "-@": -1, "&": 1, "|": 1, "^": 1, size: 1, quo: 1, fdiv: 1.0, numerator: 1, denominator: 1,
  real?: true, integer?: true, finite?: true, infinite?: nil, "zero?": false, "negative?": false, truncate: 1, round: 1, abs: 1, name: "a", exception: RuntimeError.new, "[]": 1, keys: [], next: 1, min: 0, max: 1
}.freeze

def answering(*names)
  thing = Object.new
  names.each { |name| gives = GIVES.fetch(name, 1); thing.define_singleton_method(name) { |*all, &run| name == :each && run ? (run.call(1); self) : gives } }
  thing
end

PLAIN = {
  "nil" => nil, "false" => false, "true" => true, "0" => 0, "1" => 1, "-1" => -1, "2**70" => 2**70, "1.5" => 1.5, "3r" => 3r, "1i" => 1i, "a String" => "a", "\"\"" => "", "\"0\"" => "0", "a Symbol" => :a, "[]" => [], "[1]" => [1], "[\"a\"]" => ["a"],
  "[[1, 2]]" => [[1, 2]], "{}" => {}, "a Hash" => { a: 1 }, "a Range" => (0..1), "a Range without end" => (0..), "a Regexp" => /a/, "an Object" => Object.new, "a Class" => String, "a Module" => Kernel, "a Time" => Time.at(0), "a Proc" => proc { 1 },
  "a Method" => 1.method(:+), "an Enumerator" => [1].each, "an IO" => $stderr, "a Set" => Set[1], "a Struct" => Pair.new(1, 2), "an Exception" => RuntimeError.new("a"), "an Encoding" => Encoding::UTF_8, "a Random" => Random.new(1), "a sequence" => 1.step(3, 2), "a BigDecimal" => BigDecimal("1.5")
}.freeze
LISTED = %i[to_str to_int to_path to_ary to_hash to_proc read].to_h { ["answers #{_1}", answering(_1)] }.freeze

RECEIVERS = {
  "String" => ["abc", "", "a b\nc", "12", "あ"], "Symbol" => [:abc, :""], "Array" => [[1, 2, 3], [], ["a", "b"], [nil], [[1, 2]], [:a]], "Hash" => [{ a: 1 }, {}, { "a" => { b: 1 } }, Hash.new { |_, key| key }, { a: nil }],
  "Integer" => [5, 0, -3, 2**70], "Float" => [1.5, 0.0, Float::INFINITY, Float::NAN], "Rational" => [3r, 0r], "Complex" => [1i], "Range" => [(1..3), (1...1), (1..), ("a".."c"), (1.0..2.0), (nil..nil)], "Regexp" => [/a/, /z/, /(?<n>a)/],
  "MatchData" => [/(?<n>a)(b)?/.match("a")], "Time" => [Time.at(0), Time.at(0).utc], "Set" => [Set[1, 2], Set[], Set["a"]], "Struct" => [Pair.new(1, 2), Pair.new(nil, nil)], "NilClass" => [nil], "TrueClass" => [true], "FalseClass" => [false],
  "Random" => [Random.new(1)], "Proc" => [proc { |a| a }, lambda { |a| a }], "Enumerator" => [[1, 2].each, [].each], "Object" => [Object.new, 1, "a"], "Module" => [String, Comparable], "Class" => [String]
}.freeze
SINGLETONS = { "Math" => Math, "Regexp" => Regexp, "Time" => Time, "Array" => Array, "Hash" => Hash, "String" => String, "Range" => Range, "Random" => Random, "Rational" => nil, "Struct" => nil, "File" => File, "Integer" => Integer, "Set" => Set, "Symbol" => Symbol }.compact.freeze
FILE = %i[basename dirname extname join split expand_path absolute_path absolute_path? fnmatch fnmatch? exist? file? directory? zero? size?].freeze
KERNEL = %i[Integer Float String Array Rational Complex Hash format sprintf rand].freeze
SKIPPED = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec eval define_method send __send__ public_send method_missing freeze trap exit abort fork exec system spawn sleep gets test syscall
             remove_method undef_method remove_const alias_method attr attr_accessor attr_reader attr_writer include prepend extend private public protected module_function private_class_method public_class_method private_constant public_constant
             deprecate_constant const_set class_variable_set remove_class_variable remove_instance_variable instance_variable_set define_singleton_method refine using autoload set_temporary_name inherited included extended prepended const_added method_added
             display srand new_seed initialize initialize_copy initialize_dup initialize_clone raise throw catch loop binding caller caller_locations warn enum_for to_enum const_missing ruby2_keywords undefined_instance_methods].to_set.freeze

environment = RBS::Environment.from_loader(RBS::EnvironmentLoader.new.tap { |it| it.add(library: "bigdecimal", version: nil) }).resolve_type_names
BUILDER = RBS::DefinitionBuilder.new(env: environment)
CHECK = RBS::Test::TypeCheck.new(self_class: Object, builder: BUILDER, sample_size: 100, unchecked_classes: [])

# The values that suit a declared type, in several states, the most usual
# first.
def suiting(type)
  case type
  when RBS::Types::Optional then suiting(type.type) + [nil]
  when RBS::Types::Union then type.types.flat_map { suiting(_1).first(4) }.uniq(&:inspect)
  when RBS::Types::Alias then suiting(BUILDER.expand_alias2(type.name, type.args))
  when RBS::Types::Literal then [type.literal]
  when RBS::Types::Bases::Bool then [true, false]
  when RBS::Types::Bases::Nil then [nil]
  when RBS::Types::Tuple then [type.types.map { suiting(_1).first }]
  when RBS::Types::Interface
    { "_ToStr" => ["a"], "_ToInt" => [1, 0, 10], "_ToS" => ["a"], "_ToAry" => [[1]], "_Each" => [[1]], "_ToHash" => [{ a: 1 }], "_ToF" => [1.5] }.fetch(type.name.name.to_s, [1])
  when RBS::Types::ClassInstance
    { "String" => ["a", "", "abc", "z", "a-c"], "Integer" => [1, 0, 10, -1, -10, 2], "Float" => [1.5, 0.0], "Numeric" => [1, 0, 1.5], "Symbol" => [:a, :z], "Regexp" => [/a/, /z/], "Array" => [[1], [], ["a"]], "Hash" => [{ a: 1 }, {}], "Range" => [(0..1), (5..9)],
      "Rational" => [1r], "Complex" => [1i], "Time" => [Time.at(0)], "Module" => [String], "Class" => [String], "Encoding" => [Encoding::UTF_8], "Set" => [Set[1]], "Random" => [Random.new(1)], "BigDecimal" => [BigDecimal("1.5")] }.fetch(type.name.name.to_s, [1])
  else [1, "a", nil, 0]
  end
end

# Whether the type takes the value. A type variable, self, and untyped say
# nothing, so they take each.
def takes?(type, value)
  case type
  when RBS::Types::Bases::Any, RBS::Types::Variable, RBS::Types::Bases::Top, RBS::Types::Bases::Self, RBS::Types::Bases::Instance then true
  when RBS::Types::Optional then value.nil? || takes?(type.type, value)
  when RBS::Types::Union then type.types.any? { takes?(_1, value) }
  when RBS::Types::Alias then takes?(BUILDER.expand_alias2(type.name, type.args), value)
  when RBS::Types::Interface
    names = BUILDER.build_interface(type.name).methods.keys
    kind = Kernel.instance_method(:singleton_class).bind_call(value) rescue value.class
    names.all? { |name| kind.method_defined?(name) }
  when RBS::Types::ClassInstance then (kind = Object.const_get(type.name.to_s.delete_prefix("::")) rescue nil) ? kind === value : true
  when RBS::Types::ClassSingleton, RBS::Types::Proc, RBS::Types::Record then true
  else CHECK.value(value, type)
  end
end

GIVEN_UP = Class.new(Exception)
def comes_back?(receiver, name, given, keywords, block)
  receiver = receiver.dup rescue receiver
  given = given.map { _1.is_a?(String) || _1.is_a?(Array) || _1.is_a?(Hash) ? _1.dup : _1 }
  catch(:reached) do
    turns = 0
    run = block ? proc { |*| (turns += 1) > 3 ? throw(:reached, true) : 1 } : nil
    Timeout.timeout(2, GIVEN_UP) { receiver.__send__(name, *given, **keywords, &run) }
    true
  end
rescue GIVEN_UP
  warn "slow: #{name} #{given.inspect[0, 60]}"
  false
rescue Exception
  false
end

# Each place of a method: the overloads that have it, by the count of the
# positional arguments and the keyword.
def places(method)
  method.defs.flat_map do |definition|
    function = definition.type.type
    next [] unless function.is_a?(RBS::Types::Function)

    required = function.required_positionals + function.trailing_positionals
    counts = (function.required_positionals.size..(function.required_positionals.size + function.optional_positionals.size)).to_a
    all = function.required_positionals + function.optional_positionals
    all += [function.rest_positionals] * 2 if function.rest_positionals
    counts += [all.size - 1, all.size].select { _1 >= 0 } if function.rest_positionals
    next [] if function.trailing_positionals.any?

    keywords = function.required_keywords.merge(function.optional_keywords)
    counts.uniq.flat_map do |count|
      shape = all.first(count).map(&:type)
      shape.each_index.map { [count, _1, shape, function.required_keywords.transform_values(&:type), !!definition.type.block, required.size] } +
        keywords.keys.map { |key| [count, key, shape, keywords.slice(*function.required_keywords.keys, key).transform_values(&:type), !!definition.type.block, required.size] }
    end
  end
end

def ask(receivers, name, places, all)
  taken = {}
  try = lambda do |label, value, place, shape, keywords, receiver, others, block|
    next if taken.key?(label)

    given = others.dup
    words = keywords.to_h { |key, type| [key, key == place ? value : suiting(type).first] }
    given[place] = value if place.is_a?(Integer)
    taken[label] = [receiver, given, words, block] if comes_back?(receiver, name, given, words, block)
  end
  places.each do |_, place, shape, keywords, _,|
    own = shape.each_index.map { |at| at == place ? [nil] : suiting(shape[at]).then { all ? _1 : _1.first(1) } }
    states = own.empty? ? [[]] : own.first.product(*own.drop(1)).first(all ? 60 : 1)
    blocks = all ? [false, true] : [places.first[4]]
    values = PLAIN.merge(LISTED)
    if all
      names = []
      states.first(4).each { |others| receivers.each { |receiver| blocks.each { |block| words = keywords.to_h { |key, type| [key, key == place ? Recorder.new(names) : suiting(type).first] }; given = others.dup; given[place] = Recorder.new(names) if place.is_a?(Integer); comes_back?(receiver, name, given, words, block) } } }
      names = names.uniq & GIVES.keys
      values = values.merge(names.to_h { ["answers #{_1}", answering(_1)] })
      values["answers #{names.sort.first(12).join(", ")}"] = answering(*names) if names.size > 1
    end
    values.each { |label, value| receivers.each { |receiver| states.each { |others| blocks.each { |block| try.(label, value, place, shape, keywords, receiver, others, block) } } } }
  end
  taken
end

rows = 0
wrong = 0
held = 0
asked = RECEIVERS.map { |name, receivers| [name, "#", receivers, BUILDER.build_instance(RBS::TypeName.parse("::#{name}"))] } + SINGLETONS.map { |name, it| [name, ".", [it], BUILDER.build_singleton(RBS::TypeName.parse("::#{name}"))] } + [["Kernel", ".", [Kernel], BUILDER.build_singleton(RBS::TypeName.parse("::Kernel"))]]
asked.each do |name, mark, receivers, definition|
  next unless ARGV.empty? || ARGV.include?(name)

  definition.methods.each do |method, body|
    next if SKIPPED.include?(method) || (name == "File" && !FILE.include?(method)) || (name == "Kernel" && !KERNEL.include?(method))
    next if mark == "#" && !receivers.first.respond_to?(method)
    next if %w[Object Module Class].include?(name) == false && body.defs.all? { %w[::Kernel ::Object ::BasicObject].include?(_1.implemented_in.to_s) } && name != "Kernel"
    next if mark == "." && body.defs.all? { %w[::Kernel ::Object ::BasicObject ::Module ::Class].include?(_1.implemented_in.to_s) } && name != "Kernel"

    # A place is one of the call as written: how many arguments it has.
    places(body).group_by { [_1[0], _1[1]] }.each do |(count, place), forms|
      types = forms.map { |form| place.is_a?(Integer) ? form[2][place] : form[3][place] }
      few = ask(receivers.first(3), method, forms, false)
      next if few.empty?

      rows += 1
      outside = ->(taken) { taken.keys.reject { |label| value = PLAIN.merge(LISTED)[label]; label.start_with?("answers") && !LISTED.key?(label) ? types.any? { |type| takes?(type, answering(*label.delete_prefix("answers ").split(", ").map(&:to_sym))) } : types.any? { |type| takes?(type, value) } } }
      next if outside.(few).any?

      held += 1
      more = ask(receivers, method, forms, true)
      found = outside.(more)
      next if found.empty?

      wrong += 1
      receiver, given, words, block = more[found.first]
      shown = given.map { |it| (it.inspect rescue "a thing")[0, 24] }
      puts format("%-28s %-9s %-34s takes %s", "#{name}#{mark}#{method}", "#{place.is_a?(Integer) ? "#{place + 1} of #{count}" : "#{place}:"}", types.map(&:to_s).uniq.join(" | ")[0, 34], found.first(5).join(", "))
      puts "    #{(receiver.inspect rescue "it")[0, 30]}.#{method}(#{(shown + words.map { |key, it| "#{key}: #{it.inspect[0, 24]}" }).join(", ")})#{" { }" if block}" if ENV["SHOW"] != "0"
    end
  end
end
puts "#{rows} places asked, #{held} where the short list finds nothing outside the declared type, #{wrong} of them take more"
