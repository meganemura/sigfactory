# frozen_string_literal: true

# Holds ShownCallers.lean to Ruby. The Lean file proves what follows from its
# relation Runs, but Runs itself is a claim about which calls a Ruby program
# can make, and no proof checks that. This test writes small tables of call
# sites out as Ruby classes, runs them, and compares the calls Ruby made with
# the ones Runs gives, and the theorem `shown` with what Ruby did. It also
# holds the definition of Closed to its description, read a second time here.
#
# Its boundary: two methods with one required parameter, public calls on self,
# and four values. The premise on libraries (`lib`) is empty throughout, and
# whether a reader of real texts builds the right table is not asked.

require "open3"
require "set"
require "tmpdir"
require "fileutils"

# A name or an argument is a number (a literal), :own, or :computed.
Site = Data.define(:host, :name, :arg)

METHODS = { 1 => :m1, 2 => :m2 }.freeze
# A computed value is any number in the model. Two that name a method and two
# that name none stand for all of them, as no rule tells others apart.
VALUES = METHODS.merge(10 => :a, 11 => :b).freeze
NUMBERS = VALUES.invert.freeze
ACCEPTED = [[1], [2], [1, 2]].freeze
SITES = [nil, 1, 2].product([1, 2, :own, :computed], [1, 2, 10, :own, :computed]).map { Site.new(*_1) }.freeze
SAMPLES = 400
SEED = 20_261_222

def tables
  random = Random.new(SEED)
  sampled = Array.new(SAMPLES) { Array.new(random.rand(3..4)) { SITES.sample(random:) } }
  # Both orders of a pair, since Ruby runs the sites in order and the model has none.
  SITES.map { [_1] } + SITES.product(SITES) + sampled
end

# --- What Ruby does

# Included in each class made from a table. It holds only the bookkeeping, so
# that every call between bodies is one Ruby itself dispatches.
module Recorder
  def entered = @entered ||= Set.new

  # A name that no method has runs nothing. Any other NoMethodError is a fault
  # of this test, and hiding it would make the two sides agree for no reason.
  def missing(error, name)
    raise error unless error.receiver.equal?(self) && error.name == name && !METHODS.value?(name)
  end
end

def ruby_value(arg, host, variable)
  case arg
  when Integer then [VALUES.fetch(arg).inspect, nil]
  when :own then host ? ["p", nil] : [variable, variable]
  when :computed then [variable, variable]
  end
end

def ruby_call(site)
  value, any_value = ruby_value(site.arg, site.host, "v")
  if site.name.is_a?(Integer)
    call = "#{METHODS.fetch(site.name)}(#{value})"
  else
    name, any_name = ruby_value(site.name, site.host, "n")
    call = "begin; public_send(#{name}, #{value}); rescue NoMethodError => e; missing(e, #{name}); end"
  end
  [any_value, any_name].compact.reduce(call) { |code, variable| "VALUES.each_value { |#{variable}| #{code} }" }
end

def ruby_runs(table)
  bodies = METHODS.map do |number, name|
    calls = table.select { _1.host == number }.map { ruby_call(_1) }
    # A body does the same each time it gets the same value, so a second entry
    # adds no pair, and returning there ends a table that calls itself.
    "def #{name}(p)\nreturn unless entered.add?([:#{name}, p])\n#{calls.join("\n")}\nend"
  end
  object = Class.new { include Recorder }.tap { _1.class_eval(bodies.join("\n")) }.new
  object.instance_eval(table.reject(&:host).map { ruby_call(_1) }.join("\n"))
  object.entered.to_set { |name, value| [NUMBERS.fetch(name), NUMBERS.fetch(value)] }
end

# --- What the model says

def gives(arg, held)
  case arg
  when Integer then [arg]
  when :own then held ? [held] : VALUES.keys
  when :computed then VALUES.keys
  end
end

# The least set closed under `top` and `call`; `byLib` gives nothing here. The
# model also runs a name that no method has. Ruby has no body to enter there,
# and no site is hosted there, so those pairs are left out.
def model_runs(table)
  runs = Set.new
  loop do
    found = table.flat_map do |site|
      held = site.host ? runs.filter_map { |method, value| value if method == site.host } : [nil]
      held.flat_map { gives(site.name, _1).product(gives(site.arg, _1)) }
    end
    found.select! { |method, _| METHODS.key?(method) }
    return runs if runs.superset?(found.to_set)

    runs.merge(found)
  end
end

def literals_given(table, method)
  table.select { _1.name == method }.map(&:arg).grep(Integer)
end

# Written from the description of Closed, not from its term, so that a guard
# compares two readings. `quiet` holds by itself: no library calls anything.
def closed?(table, accepted)
  named = table.none? { _1.name == :computed }
  spelled = table.select { accepted.include?(_1.name) }.all? { _1.arg.is_a?(Integer) }
  handed = table.select { _1.name == :own }.map(&:host).uniq.all? do |host|
    accepted.include?(host) && !literals_given(table, host).intersect?(accepted)
  end
  named && spelled && handed
end

# --- Comparing

def lean(table)
  arg = ->(value) { value.is_a?(Integer) ? ".lit #{value}" : ".#{value}" }
  sites = table.map { "⟨#{_1.host ? "some #{_1.host}" : "none"}, #{arg.(_1.name)}, #{arg.(_1.arg)}⟩" }
  "[#{sites.join(", ")}]"
end

def faults(table, ruby = ruby_runs(table), model = model_runs(table))
  found = []
  found << "Ruby ran #{(ruby - model).to_a}, which Runs lacks" unless ruby.subset?(model)
  found << "Runs has #{(model - ruby).to_a}, which Ruby did not run" unless model.subset?(ruby)
  ACCEPTED.select { closed?(table, _1) }.each do |accepted|
    hidden = ruby.reject { |method, value| !accepted.include?(method) || literals_given(table, method).include?(value) }
    found << "Closed holds for #{accepted}, but Ruby ran #{hidden}, which no site shows" if hidden.any?
  end
  found
end

# A sampled table may hold sites that have no part in its fault.
def reduce(table)
  smaller = table.each_index.map { |index| table[0...index] + table[index + 1..] }.find { faults(_1).any? }
  smaller ? reduce(smaller) : table
end

def lean_disagreement(cases)
  header = ["import ShownCallers", "open Sigfactory.ShownCallers"]
  guards = cases.map { |table, accepted, closed| "#guard decide (Closed nobody #{lean(table)} #{accepted}) == #{closed}" }
  Dir.mktmpdir do |dir|
    FileUtils.cp(File.join(__dir__, "ShownCallers.lean"), dir)
    file = File.join(dir, "Replay.lean")
    File.write(file, (header + guards).join("\n") + "\n")
    output, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir },
                                     File.expand_path("../../bin/lean-run", __dir__), "--check", file)
    return if status.success?

    # Lean stops after some number of errors, so how many it printed says
    # nothing. The tables grow, so the first refused guard is a smallest one.
    line = output[/Replay\.lean:(\d+):\d+: error/, 1]
    return "Lean did not reach the guards:\n#{output[0, 2000]}" unless line && Integer(line) > header.size

    table, accepted, closed = cases.fetch(Integer(line) - header.size - 1)
    "A guard failed: Closed is not #{closed} in Lean for #{accepted} on\n  #{lean(table)}"
  end
end

all = tables
cases = []
failing = []
counts = Hash.new(0)
all.each do |table|
  ruby = ruby_runs(table)
  model = model_runs(table)
  counts[:pairs] += (ruby | model).size
  failing << table if faults(table, ruby, model).any?
  ACCEPTED.each do |accepted|
    closed = closed?(table, accepted)
    cases << [table, accepted, closed]
    next unless closed

    counts[:closed] += 1
    hosts = table.select { _1.name == :own }.map(&:host) & accepted
    counts[:by_name] += 1 if hosts.any?
    # A host that never runs says nothing of the calls it makes by name.
    counts[:by_name_run] += 1 if ruby.any? { |method, _| hosts.include?(method) }
  end
end

puts "#{all.size} tables, #{cases.size} cases, #{counts[:closed]} where Closed holds, " \
     "#{counts[:by_name]} of them with an accepted method that calls by its parameter " \
     "(#{counts[:by_name_run]} where it ran), #{counts[:pairs]} pairs compared"

problems = []
if failing.any?
  table = failing.map { reduce(_1) }.min_by(&:size)
  problems << "#{failing.size} tables failed. The smallest:\n  #{lean(table)}\n  #{faults(table).join("\n  ")}"
end
problems << "no accepted method that calls by its parameter ran, so the theorem was not tried" if counts[:by_name_run].zero?
problems << lean_disagreement(cases)
problems.compact!
abort problems.join("\n") if problems.any?
puts "Ruby, Runs, and Closed agree"
