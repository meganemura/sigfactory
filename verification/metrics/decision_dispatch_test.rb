# frozen_string_literal: true

require_relative "decision_slots"
require_relative "../lean/selector_replay"

# Compare unbound method identities within one process and one receiver.
class DispatchProbe
  def initialize(receiver)
    @root = receiver.singleton_class
    @tokens = {}
  end

  def paths
    %i[Integer keep].map do |name|
      method = @root.instance_method(name)
      @tokens[[name, method.owner, method]] ||= @tokens.size
    rescue NameError
      nil
    end
  end
end

source = 'keep(Integer("1"))'
site, _, origin, = DecisionSlots.extract(source, :keep).fetch(0)
klass = Class.new { def keep(x) = x }
obj = klass.new
probe = DispatchProbe.new(obj)
base = probe.paths
lines = ["import DecisionDispatch", "open Sigfactory.DecisionDispatch Sigfactory.DecisionRevision",
         "def replay (xs : List Sigfactory.LookupPair.Path) := " \
         "check [⟨none,#{site},#{origin},false⟩] (fun _ => manifest #{source.bytes} [1] xs 0) " \
         "[(Sigfactory.DecisionSlots.stamp none #{site} #{origin} false, ⟨#{source.bytes},#{base},[1]⟩,0)] [(0,[])]"]
test = lambda do |expected, value|
  raise unless obj.instance_eval(source) == value
  paths = probe.paths.map { |id| "[some (.body #{id})]" }
  lines << "#guard replay [#{paths.join(',')}] == #{expected}"
end
test.call(true, 1)
klass.class_eval { def unrelated = 5 }
test.call(true, 1)
def obj.Integer(*) = nil
test.call(false, nil)
obj.singleton_class.remove_method(:Integer)
test.call(true, 1)
klass.class_eval { def keep(x) = x + 1 }
test.call(false, 2)
klass.prepend(Module.new { def keep(x) = x })
test.call(false, 1)
def obj.Integer(*) = nil
test.call(false, nil)
klass.undef_method(:Integer)
obj.singleton_class.remove_method(:Integer)
raise unless probe.paths.first.nil?
lines << "#guard !replay [[],[some (.body 1)]]"
lines << "#guard !replay [[none, some (.body 0)],[some (.body 1)]]"
SelectorReplay.verify(lines)
puts "Seven live dispatch snapshots and two unavailable-path controls passed"
