# frozen_string_literal: true

require_relative "../lean/selector_replay"

class ParentWrite
  def initialize(mode, observed)
    observed << self
    observed << @flag if mode == :emit
    @flag = "parent" if mode == :overwrite
    raise ArgumentError if mode == :raise || (mode == :conditional && @flag.nil?)
    mode == :same ? "child" : "parent"
  end
end

class WriteFirst < ParentWrite
  def initialize(mode, observed)
    @flag = "child"
    super
  end
end

class WriteLast < ParentWrite
  def initialize(mode, observed)
    super
    @flag = "child"
  end
end

def observe(klass, mode, direct)
  seen = []
  begin
    answer = direct ? klass.allocate.send(:initialize, mode, seen) : klass.new(mode, seen)
    raise unless direct || answer.equal?(seen.first)
    exit_kind = direct ? answer : :returned
  rescue ArgumentError
    exit_kind = :raised
  end
  [exit_kind, seen.fetch(0).instance_variable_get(:@flag), seen.drop(1)]
end

lines = [<<~LEAN]
  import SuperWrite
  open Sigfactory.SuperWrite Sigfactory.FallbackEffects
  def write (_ : Nat) := 1
  def parent (mode s : Nat) : Obs :=
    let exit := if mode == 3 || (mode == 4 && s == 0) then Sigfactory.ControllerRenders.Outcome.raises
      else .returns (.string (if mode == 5 then 1 else 2))
    ⟨exit, if mode == 2 then 2 else s, if mode == 1 then [s] else []⟩
LEAN
counts = Hash.new(0)
%i[plain emit overwrite raise conditional same].each_with_index do |mode, id|
  [true, false].each do |direct|
    a = observe(WriteFirst, mode, direct)
    b = observe(WriteLast, mode, direct)
    view = direct ? "" : "constructor"
    counts[[direct, a == b]] += 1
    lines << "#guard decide (#{view} (first write (parent #{id}) 0) = " \
      "#{view} (last write (.string 1) (parent #{id} 0))) == #{a == b}"
  end
end
SelectorReplay.verify(lines)
puts counts.inspect
