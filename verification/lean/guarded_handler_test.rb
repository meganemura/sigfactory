# frozen_string_literal: true

require_relative "selector_replay"

class GuardBase
  attr_reader :log

  def run(name, args)
    @log = []
    value = public_send(name, *args)
    raise unless value == :ok
    @log
  end

  private def method_missing(name, *args)
    @log << 3
    :ok
  end
end

class GuardMiddle < GuardBase
  private def method_missing(name, *args)
    @log << 2
    return :ok if name == :beta && args.size == 1
    super
  end
end

class GuardChild < GuardMiddle
  private def method_missing(name, *args)
    @log << 1
    return :ok if name == :alpha && args.empty?
    super
  end
end

obj = GuardChild.new
inputs = %i[alpha beta gamma].product([[], [nil], [false], [1, 2]])
before = inputs.map { |name, args| obj.run(name, args) }
GuardMiddle.include(Module.new do
  private def method_missing(name, *args)
    @log << 4
    :ok
  end
end)

lines = ["import GuardedHandler", "open Sigfactory.GuardedHandler Sigfactory.HandlerPath",
  'def gs : Nat → Rule | 1 => .guarded ⟨"alpha",0⟩ | 2 => .guarded ⟨"beta",1⟩ | _ => .terminal']
changed = 0
inputs.each_with_index do |(name, args), i|
  after = obj.run(name, args)
  changed += 1 if before[i] != after
  c = %Q((calls gs "#{name}" #{args.size}))
  lines << "#guard trace #{c} [.body 1,.body 2,.body 3] == #{before[i]}"
  lines << "#guard trace #{c} [.body 1,.body 2,.body 4,.body 3] == #{after}"
  lines << "#guard [1,2].all #{c} == #{before[i] != after}"
end
SelectorReplay.verify(lines)
puts "#{changed}/#{inputs.size} traces changed"
