# frozen_string_literal: true

require_relative "../lean/selector_replay"

class FreezingParent
  def initialize(freeze_it, fail_it, escape)
    escape << self
    @flag = true
    freeze if freeze_it
    raise ArgumentError if fail_it
  end
end
class Early < FreezingParent
  def initialize(freeze_it, fail_it, escape)
    @flag = true
    super
  end
end
class Late < FreezingParent
  def initialize(freeze_it, fail_it, escape)
    super
    @flag = true
  end
end

def outcome(klass, freeze_it, fail_it)
  escape = []
  kind = begin
    klass.new(freeze_it, fail_it, escape)
    "normal"
  rescue FrozenError
    "frozenWrite"
  rescue ArgumentError
    "parentError"
  end
  row = escape.fetch(0)
  raise unless row.instance_variable_get(:@flag) == true && row.frozen? == freeze_it
  "(.#{kind}, #{row.frozen?}, 1, [])"
end

lines = ["import FrozenSuper", "open Sigfactory.FrozenSuper Sigfactory.FallbackEffects"]
[true, false].product([true, false]).each do |freeze_it, fail_it|
  parent = "(⟨#{fail_it ? ".raises" : ".returns .nil_"}, 1, []⟩ : Obs)"
  lines << "#guard decide (observe #{parent} #{freeze_it} = #{outcome(Early, freeze_it, fail_it)})"
  lines << "#guard decide (delayed (fun _ => 1) (.other 1) #{parent} #{freeze_it} = #{outcome(Late, freeze_it, fail_it)})"
end
SelectorReplay.verify(lines)
