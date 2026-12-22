# frozen_string_literal: true

# Holds BornObjects.lean to Ruby. The Lean file proves what follows from its
# events, but that those are the ways a variable of a Ruby object gets its
# value is a claim about Ruby, and no proof checks it. This test runs every
# list of up to four events on two objects of a real class and compares what
# a read then meets with what the model says, checks the two theorems on
# those lists, and hands a sample to Lean, so the model read here a second
# time is the one the proofs are about.
#
# How an event becomes Ruby:
#
# * `new` calls Crate.new in a fiber, and `initialize` stops before its
#   write. Until the fiber goes on, no code but `initialize` has the object,
#   which is the model's `hidden`.
# * `init` lets `initialize` write and return. `escape` lets it return with
#   no write.
# * `write` is a def of the class that writes the variable. `copy` is `dup`
#   for an even object and `clone` for an odd one. `alloc` is `allocate`.
#   `unset` is `remove_instance_variable`.
# * `revive` is Marshal.load of bytes written by hand, as data from another
#   program is: they name the class and, where a value comes, the variable.
#
# Its boundary: one class with a superclass of Ruby's own that builds nothing
# (Object), one variable, two objects, values 1 and 2. Which calls of a
# library stand for `alloc` and `revive` is not asked here.
#
#   ruby verification/lean/born_objects_test.rb

require "fileutils"
require "open3"
require "tmpdir"

class Crate
  attr_reader :x

  def initialize
    order, value = Fiber.yield
    @x = value if order == :init
  end

  def put(value) = @x = value
end

# The events run on real objects.
class World
  def initialize
    @objects = {}
    @births = {}
  end

  def apply(event)
    kind, o, arg = event
    case kind
    when :new
      return if known?(o)

      @births[o] = Fiber.new { @objects[o] = Crate.new }.tap(&:resume)
    when :init then @births.delete(o)&.resume(:init, arg)
    when :escape then @births.delete(o)&.resume(:escape, nil)
    when :write then @objects[o]&.put(arg)
    when :copy
      return if known?(o) || !@objects.key?(arg)

      @objects[o] = o.even? ? @objects[arg].dup : @objects[arg].clone
    when :alloc then @objects[o] = Crate.allocate unless known?(o)
    when :revive then @objects[o] = Marshal.load(dumped(arg)) unless known?(o)
    when :unset
      object = @objects[o]
      object.remove_instance_variable(:@x) if object&.instance_variable_defined?(:@x)
    end
  end

  def slot(o)
    return [:seen, @objects[o].x] if @objects.key?(o)

    @births.key?(o) ? [:hidden] : [:absent]
  end

  private

  def known?(o) = @objects.key?(o) || @births.key?(o)

  # An object of Crate in Marshal's form 4.8, with no variable or with @x.
  def dumped(value)
    head = "\x04\bo:\nCrate".b
    value ? head + "\x06:\a@xi".b + (value + 5).chr : head + "\x00".b
  end
end

# BornObjects.step, read a second time.
def step(state, event)
  kind, o, arg = event
  slot = state.fetch(o, [:absent])
  put = ->(now) { state.merge(o => now) }
  case kind
  when :new then slot == [:absent] ? put.([:hidden]) : state
  when :init then slot == [:hidden] ? put.([:seen, arg]) : state
  when :escape then slot == [:hidden] ? put.([:seen, nil]) : state
  when :write then slot[0] == :seen ? put.([:seen, arg]) : state
  when :copy
    old = state.fetch(arg, [:absent])
    slot == [:absent] && old[0] == :seen ? put.(old) : state
  when :alloc then slot == [:absent] ? put.([:seen, nil]) : state
  when :revive then slot == [:absent] ? put.([:seen, arg]) : state
  when :unset then slot[0] == :seen ? put.([:seen, nil]) : state
  end
end

OBJECTS = [0, 1].freeze
VALUES = [1, 2].freeze
EVENTS = OBJECTS.flat_map do |o|
  [[:new, o], [:escape, o], [:alloc, o], [:unset, o], [:copy, o, 1 - o]] +
    VALUES.flat_map { |v| [[:init, o, v], [:write, o, v]] } +
    [nil, *VALUES].map { |w| [:revive, o, w] }
end.freeze

# The type the theorems are checked for: the value 1.
TYPED = ->(value) { value == 1 }

# Keeps for `Within`: a value written or brought is of the type.
def within?(event) = %i[init write revive].include?(event[0]) ? event[2].nil? || TYPED.(event[2]) : true

# BornObjects.Built.
def built?(event)
  case event[0]
  when :new, :copy then true
  when :init, :write then TYPED.(event[2])
  else false
  end
end

def lean(event)
  kind, o, arg = event
  case kind
  when :copy, :init, :write then "Event.#{kind} #{o} #{arg}"
  when :revive then "Event.revive #{o} #{arg ? "(some #{arg})" : 'none'}"
  else "Event.#{kind} #{o}"
  end
end

def lean_slot(slot)
  return "Slot.#{slot[0]}" unless slot[0] == :seen

  "Slot.seen #{slot[1] ? "(some #{slot[1]})" : 'none'}"
end

def lean_disagreement(cases)
  header = ["import BornObjects", "open Sigfactory.BornObjects"]
  guards = cases.flat_map do |events, slots|
    OBJECTS.map { |o| "#guard decide (run [#{events.map { lean(_1) }.join(', ')}] #{o} = #{lean_slot(slots.fetch(o))})" }
  end
  Dir.mktmpdir do |dir|
    %w[HeldObjects.lean BornObjects.lean].each { FileUtils.cp(File.join(__dir__, _1), dir) }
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

lists = (1..4).flat_map { |length| EVENTS.repeated_permutation(length).to_a }
faults = []
counts = Hash.new(0)
# For each event left out of Built, a list where it is the one such event
# and a read meets nil: the event is needed, in Ruby as in the model.
needed = {}
sample = []
random = Random.new(20261222)
lists.each do |events|
  world = World.new
  events.each { world.apply(_1) }
  ruby = OBJECTS.to_h { [_1, world.slot(_1)] }
  state = events.inject({}) { |now, event| step(now, event) }
  model = OBJECTS.to_h { [_1, state.fetch(_1, [:absent])] }
  faults << "#{events.inspect}: Ruby #{ruby.inspect}, the model #{model.inspect}" if ruby != model
  read = ruby.values.select { _1[0] == :seen }.map(&:last)
  if events.all? { within?(_1) }
    counts[:within] += 1
    faults << "#{events.inspect}: every value is of the type, and a read meets #{read.inspect}" unless read.all? { _1.nil? || TYPED.(_1) }
  end
  if events.all? { built?(_1) }
    counts[:built] += 1
    faults << "#{events.inspect}: every event is built, and a read meets #{read.inspect}" unless read.all? { TYPED.(_1) }
  elsif read.include?(nil) && (others = events.reject { built?(_1) }).size == 1
    needed[others.first[0, 1] + [others.first[2].nil? ? nil : :value]] ||= events
  end
  sample << [events, ruby] if events.size <= 2 || random.rand(250).zero?
end

left_out = [[:escape, nil], [:alloc, nil], [:unset, nil], [:revive, nil]]
left_out.each { |key| faults << "no list shows that #{key.first} is needed" unless needed.key?(key) }
faults << lean_disagreement(sample) if faults.empty?
faults.compact!
if faults.empty?
  puts "#{lists.size} lists of events on real objects, #{counts[:within]} where every value is of the type, " \
       "#{counts[:built]} where every event is built, #{sample.size * OBJECTS.size} guards: Ruby, the model, and Lean agree"
  left_out.each { |key| puts "  needed: #{key.first}, as in #{needed.fetch(key).map { lean(_1) }.join(', ')}" }
else
  puts faults.first(10)
  puts "#{faults.size} disagreements"
  exit 1
end
