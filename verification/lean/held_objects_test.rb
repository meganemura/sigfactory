# frozen_string_literal: true

# Holds HeldObjects.lean to Ruby. The Lean file proves what follows from its
# relations Has and Reaches, but the two are a claim about how the code of a
# Ruby program comes by an object, and no proof checks that. This test writes
# small tables of bodies out as Ruby programs, runs them, and compares the
# effects Ruby ran on each object with the ones Reaches gives, and the theorem
# `unreached` with what Ruby did. It also holds the definitions of Closed and
# Quiet to their descriptions, read a second time here.
#
# How a table becomes a program:
#
# * The objects are two modules, Target and Other, with the same three
#   singleton methods (the keys), each of which records its receiver and name.
# * A body is a method of a module of its own. App, an object that is neither
#   module, mixes in every body. `selves` extends the named modules with it.
# * `values` reads the constant, `finds` calls Object.const_get with a name put
#   together, and `handing` is an argument from Library, which starts all runs.
# * `passes` is written in three ways, each a program of its own: an argument
#   of a call, a variable the other body reads, and the result of a call. In
#   the last, the reader calls through Library, since only a library can run
#   the other body as a module, or hand it one, for a caller that has neither.
# * The model says "in some run". One program makes all the runs: it tries each
#   computed name and each parameter in turn, and a variable is a set, so that
#   a later write does not hide an earlier one.
#
# Its boundary: up to three bodies with distinct numbers, each with a parameter
# that holds some key. Every body here is run, with each of its keys on each
# value it can have. A program that ties them together does less than the model
# says, which the theorem allows, so equality is a claim on this family alone.
# Whether a reader of real texts builds the right table is not asked, nor is
# whether the five ways are all that Ruby has.

require "open3"
require "set"
require "tmpdir"
require "fileutils"

# A name is a number (a literal), :own, or :any. `handed` and `keys` are the
# rows of the model's `handing` and `param` for this body.
Body = Data.define(:id, :selves, :values, :finds, :handed, :passes, :sends, :direct, :keys)

KEYS = { 1 => :writer, 2 => :reader, 3 => :other }.freeze
OBJECTS = { 7 => :Target, 8 => :Other }.freeze
WATCHED = 7
WRITER = 1
NAMES = [1, 2, :own, :any].freeze
# The third key lets a parameter hold neither the writer nor the reader.
PARAMETERS = [[3], [1], [2], [1, 2]].freeze
WAYS = %i[argument variable result].freeze
SAMPLES = 10_000
# Lean reads this many of the single bodies and as many of the samples: a guard
# costs it more time than a program costs Ruby.
GUARDED = 1_000
SEED = 20_261_222

def singles
  one = [[], [7], [8]]
  direct = [[], *NAMES.map { [[7, _1]] }, [[8, :any]]]
  one.product(one, [false, true], one, [[], [0]], [[], *NAMES.map { [_1] }], direct, PARAMETERS).map { [Body.new(0, *_1)] }
end

# Most fields of a body stay empty, so that often one way alone brings the
# object and the bodies it is passed to are not holders for a second reason.
def sampled(random)
  size = random.rand(2..3)
  some = ->(list, chance) { list.select { random.rand < chance } }
  Array.new(size) do |id|
    Body.new(id, some.(OBJECTS.keys, 0.1), some.(OBJECTS.keys, 0.1), random.rand < 0.06, some.(OBJECTS.keys, 0.1),
             some.((0...size).to_a, 0.35), some.(NAMES, 0.25), some.(OBJECTS.keys.product(NAMES), 0.04),
             PARAMETERS.sample(random:))
  end
end

# --- What Ruby does

# The effects, on both modules and on App, so that no call in a body can fail
# and nothing has to be rescued.
module Effects
  RUN = Set.new
  KEYS.each_value { |key| define_method(key) { RUN.add([self, key]) } }
end

# Starts the bodies, as a library would, and keeps the guard that ends a cycle
# of bodies. No effect is run from here, so each one recorded is a body's.
module Library
  class << self
    def load(table, way)
      @table = table
      @way = way
      @entered = Set.new
      Effects::RUN.clear
    end

    def run(id)
      body = @table.fetch(id)
      receivers = [App, *body.selves.map { Object.const_get(OBJECTS.fetch(_1)) }]
      given = [App, *body.handed.map { Object.const_get(OBJECTS.fetch(_1)) }]
      receivers.product(body.keys, given).flat_map { |on, key, value| on.public_send(:"body_#{id}", KEYS.fetch(key), value) }
    end

    # A body does the same each time it is called with the same values, so one
    # entry is enough. Where it returns what it had, a caller needs the result
    # of every call, and only a body that is still running is not entered: what
    # comes round to it that way it had already. A variable makes no cycle.
    def enter?(id, entry)
      case @way
      when :argument then @entered.add?([id, entry])
      when :result then @entered.add?(id)
      when :variable then true
      end
    end

    def leave(id) = (@entered.delete(id) if @way == :result)
  end
end

def ruby_call(receiver, name)
  case name
  when Integer then "#{receiver}.#{KEYS.fetch(name)}"
  when :own then "#{receiver}.public_send(name)"
  when :any then "%w[wri rea oth].zip(%w[ter der er]) { |a, b| #{receiver}.public_send(a + b) }"
  end
end

def ruby_body(body, table, way)
  had = ["self", "given", *body.values.map { OBJECTS.fetch(_1) }]
  had << '*%w[Tar Oth].zip(%w[get er]).map { |a, b| Object.const_get(a + b) }' if body.finds
  had << "*KEPT_#{body.id}" if way == :variable
  had.concat(table.select { _1.passes.include?(body.id) }.map { "*Library.run(#{_1.id})" }) if way == :result
  uses = body.sends.map { ruby_call("value", _1) }
  uses.concat(body.passes.map { "KEPT_#{_1}.add(value)" }) if way == :variable
  if way == :argument
    uses.concat(body.passes.flat_map { |id| table.fetch(id).keys.map { "App.body_#{id}(:#{KEYS.fetch(_1)}, value)" } })
  end
  <<~RUBY
    KEPT_#{body.id} = Set.new
    module Body#{body.id}
      def body_#{body.id}(name, given)
        return [] unless Library.enter?(#{body.id}, [self, name, given])
        #{body.direct.map { |object, name| ruby_call(OBJECTS.fetch(object), name) }.join("\n    ")}
        had = [#{had.join(", ")}]
        had.each do |value|
          #{uses.join("\n      ")}
        end
        Library.leave(#{body.id})
        had
      end
    end
  RUBY
end

def ruby_program(table, way)
  modules = OBJECTS.map do |object, name|
    mixed = ["Effects", *table.select { _1.selves.include?(object) }.map { "Body#{_1.id}" }]
    "module #{name}; extend #{mixed.join(", ")}; end"
  end
  app = "App = Object.new.extend(Effects, #{table.map { "Body#{_1.id}" }.join(", ")})"
  [*table.map { ruby_body(_1, table, way) }, *modules, app].join("\n")
end

def ruby_reaches(table, way)
  before = Object.constants
  Library.load(table, way)
  TOPLEVEL_BINDING.eval(ruby_program(table, way))
  # A value moves at least one variable on in each round.
  (way == :variable ? table.size : 1).times { table.each { Library.run(_1.id) } }
  modules = OBJECTS.to_h { |object, name| [Object.const_get(name), object] }
  Effects::RUN.filter_map { |on, key| [modules[on], KEYS.key(key)] if modules.key?(on) }.to_set
ensure
  (Object.constants - before).each { Object.send(:remove_const, _1) }
end

# --- What the model says

# Has as a fixed point, one line for each of its five ways. Lean cannot
# evaluate Has, so this is a reading of it. What ties it to Lean is that the
# bodies it gives an object are the smallest set for which Closed holds.
def model_has(table)
  has = Set.new
  table.each do |body|
    body.selves.each { has.add([body.id, _1]) }
    body.values.each { has.add([body.id, _1]) }
    OBJECTS.each_key { has.add([body.id, _1]) } if body.finds
    body.handed.each { has.add([body.id, _1]) }
  end
  loop do
    size = has.size
    table.each { |body| OBJECTS.each_key { |o| body.passes.each { has.add([_1, o]) } if has.include?([body.id, o]) } }
    return has if has.size == size
  end
end

def gives(body, name)
  case name
  when Integer then [name]
  when :own then body.keys
  when :any then KEYS.keys
  end
end

def model_reaches(table)
  has = model_has(table)
  table.each_with_object(Set.new) do |body, reaches|
    body.direct.each { |object, name| gives(body, name).each { reaches.add([object, _1]) } }
    held = OBJECTS.keys.select { has.include?([body.id, _1]) }
    held.product(body.sends) { |object, name| gives(body, name).each { reaches.add([object, _1]) } }
  end
end

# Written from the descriptions of Closed and Quiet, not from their terms, so
# that a guard compares two readings.
def closed?(table, holders)
  started = table.select { |body| body.finds || [body.selves, body.values, body.handed].any? { _1.include?(WATCHED) } }
  given = table.select { holders.include?(_1.id) }.flat_map(&:passes)
  (started.map(&:id) | given).all? { holders.include?(_1) }
end

def quiet?(table, holders)
  table.none? do |body|
    names = body.direct.filter_map { |object, name| name if object == WATCHED }
    names += body.sends if holders.include?(body.id)
    names.any? { gives(body, _1).include?(WRITER) }
  end
end

def holder_sets(table)
  (0..table.size).flat_map { table.map(&:id).combination(_1).to_a }
end

def smallest_closed(table) = holder_sets(table).find { closed?(table, _1) }

# --- Comparing

def lean(table)
  name = ->(value) { value.is_a?(Integer) ? ".lit #{value}" : ".#{value}" }
  bodies = table.map do |body|
    direct = body.direct.map { |object, key| "(#{object}, #{name.(key)})" }
    "⟨#{body.id}, #{body.selves}, #{body.values}, #{body.finds}, #{body.passes}, " \
      "[#{body.sends.map(&name).join(", ")}], [#{direct.join(", ")}]⟩"
  end
  "[#{bodies.join(", ")}]"
end

def lean_pairs(table, field)
  "(pairs [#{table.flat_map { |body| body.public_send(field).map { "(#{body.id}, #{_1})" } }.join(", ")}])"
end

def ways(table) = table.all? { _1.passes.empty? } ? WAYS.first(1) : WAYS

def faults(table, model = model_reaches(table), runs = ways(table).to_h { [_1, ruby_reaches(table, _1)] })
  quiet = holder_sets(table).select { closed?(table, _1) && quiet?(table, _1) }
  runs.flat_map do |way, ruby|
    found = []
    found << "Ruby ran #{(ruby - model).to_a}, which Reaches lacks" unless ruby.subset?(model)
    found << "Reaches has #{(model - ruby).to_a}, which Ruby did not run" unless model.subset?(ruby)
    found << "Closed and Quiet hold for #{quiet}, but Ruby ran the writer" if quiet.any? && ruby.include?([WATCHED, WRITER])
    found.map { "passing by #{way}: #{_1}" }
  end
end

# A table may hold entries that have no part in its fault. Bodies stay, with
# nothing in them, so that a number still names its place in the table.
def reduce(table)
  smaller = table.each_index.lazy.flat_map do |index|
    body = table[index]
    lists = %i[selves values handed passes sends direct].flat_map do |field|
      body.public_send(field).map { |entry| body.with(field => body.public_send(field) - [entry]) }
    end
    lists << body.with(finds: false) if body.finds
    lists.map { |less| table.dup.tap { _1[index] = less } }
  end.find { faults(_1).any? }
  smaller ? reduce(smaller) : table
end

def lean_disagreement(cases)
  header = ["import HeldObjects", "open Sigfactory.HeldObjects",
            "def pairs (l : List (Nat × Nat)) : Nat → Nat → Prop := fun u k => (u, k) ∈ l",
            "instance (l : List (Nat × Nat)) : DecidableRel (pairs l) := fun u k => inferInstanceAs (Decidable ((u, k) ∈ l))"]
  guards = cases.flat_map do |table, holders|
    ["#guard decide (Closed #{lean_pairs(table, :handed)} #{lean(table)} #{holders} #{WATCHED}) == #{closed?(table, holders)}",
     "#guard decide (Quiet #{lean_pairs(table, :keys)} #{lean(table)} #{holders} #{WATCHED} #{WRITER}) == #{quiet?(table, holders)}"]
  end
  Dir.mktmpdir do |dir|
    FileUtils.cp(File.join(__dir__, "HeldObjects.lean"), dir)
    file = File.join(dir, "Replay.lean")
    File.write(file, (header + guards).join("\n") + "\n")
    output, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir },
                                     File.expand_path("../../bin/lean-run", __dir__), "--check", file)
    return if status.success?

    line = output[/Replay\.lean:(\d+):\d+: error/, 1]
    return "Lean did not reach the guards:\n#{output[0, 2000]}" unless line && Integer(line) > header.size

    "Lean refused a guard:\n  #{guards.fetch(Integer(line) - header.size - 1)}"
  end
end

random = Random.new(SEED)
single = singles
samples = Array.new(SAMPLES) { sampled(random) }
counts = Hash.new(0)
failing = []
unlike = []
(single + samples).each do |table|
  model = model_reaches(table)
  runs = ways(table).to_h { [_1, ruby_reaches(table, _1)] }
  counts[:programs] += runs.size
  counts[:effects] += model.size
  failing << table if faults(table, model, runs).any?
  holders = smallest_closed(table)
  has = model_has(table)
  unlike << table unless holders == table.map(&:id).select { has.include?([_1, WATCHED]) }
  next unless quiet?(table, holders)

  counts[:quiet] += 1
  # Where no body outside the holders has a site that gives the writer, the
  # theorem says no more than a search for the key would.
  counts[:hidden] += 1 if holders.any? && !quiet?(table, table.map(&:id))
end

cases = (single.sample(GUARDED, random:) + samples.first(GUARDED)).flat_map do |table|
  [[], smallest_closed(table), holder_sets(table).sample(random:)].uniq.map { [table, _1] }
end

puts "#{single.size + samples.size} tables, #{counts[:programs]} programs, #{counts[:effects]} effects compared, " \
     "#{counts[:quiet]} tables where Closed and Quiet hold for the smallest holders (#{counts[:hidden]} with a holder " \
     "and, outside the holders, a site that gives the writer), #{cases.size * 2} guards"

problems = []
if failing.any?
  table = failing.first(50).map { reduce(_1) }.min_by { lean(_1).size }
  way = ways(table).find { |one| faults(table).any? { _1.start_with?("passing by #{one}") } }
  problems << "#{failing.size} tables failed. A small one:\n  #{lean(table)}\n  handing #{lean_pairs(table, :handed)}, " \
              "param #{lean_pairs(table, :keys)}\n  #{faults(table).join("\n  ")}\n" \
              "Its program, passing by #{way}:\n#{ruby_program(table, way)}"
end
if unlike.any?
  problems << "#{unlike.size} tables where the smallest closed holders are not the bodies that have the object. " \
              "The first:\n  #{lean(unlike.first)}"
end
problems << "no table has a site outside the holders that gives the writer, so the theorem was not tried" if counts[:hidden].zero?
problems << lean_disagreement(cases)
problems.compact!
abort problems.join("\n") if problems.any?
puts "Ruby, Reaches, Closed, and Quiet agree"
