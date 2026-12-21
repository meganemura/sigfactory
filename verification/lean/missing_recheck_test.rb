# frozen_string_literal: true

require_relative "selector_replay"

# Ordinary, synchronous methods in this fixture. A bound Method is
# process-local evidence only. No custom reflection or respond_to_missing?.
class MissingRoute
  def method_missing(name, *args)
    return super unless name == :relay
    target(*args)
  end

  def target(x, y) = [x, y]
end

def snapshot(obj, name, pin)
  current = obj.method(name)
  current == pin ? "[some (.body 1)]" : "[some (.body 2)]"
rescue NameError
  "[some .miss]"
end

lines = ["import MissingRecheck", "open Sigfactory.MissingRecheck"]
obj = MissingRoute.new
# Materialize the singleton class before capturing process-local pins.
obj.singleton_class
handler = obj.method(:method_missing)
target = obj.method(:target)
route = lambda do
  orig = snapshot(obj, :relay, nil)
  via = snapshot(obj, :method_missing, handler)
  to = snapshot(obj, :target, target)
  "⟨#{orig}, #{via}, #{to}, 1, .unknown⟩"
end
initial = route.call
check = lambda do |rows, expected|
  lines << %Q(#guard reusable 1 1 ⟨2,0,false,0⟩ .hash [#{rows.join(', ')}] == #{expected})
end
begin
  obj.public_send(:relay, 3)
  raise "expected arity failure"
rescue ArgumentError => e
  raise unless e.message.include?("given 1, expected 2")
end
check.call([initial], true)
obj.define_singleton_method(:relay) { |x| target(x, 4) }
raise unless obj.public_send(:relay, 3) == [3, 4]
check.call([route.call], false)
obj.singleton_class.remove_method(:relay)
check.call([route.call], true)
obj.define_singleton_method(:method_missing) { |_, x| target(x, 5) }
raise unless obj.public_send(:relay, 3) == [3, 5]
check.call([initial, route.call], false)
obj.singleton_class.remove_method(:method_missing)
obj.define_singleton_method(:target) { |x| [x, 6] }
raise unless obj.public_send(:relay, 3) == [3, 6]
check.call([route.call], false)
obj.singleton_class.remove_method(:target)
check.call([route.call], true)
check.call([], false)
check.call([initial.sub("1, .unknown", "2, .plain")], false)
check.call([initial.sub("some .miss", "none")], false)
check.call([initial.sub("some .miss", "some .blocked, none")], true)
check.call([initial.sub("some (.body 1)", "none, some (.body 1)")], false)
check.call([initial.sub("some (.body 1)", "some (.body 1), none")], true)
SelectorReplay.verify(lines)
puts "#{lines.size - 2} rechecks passed"
