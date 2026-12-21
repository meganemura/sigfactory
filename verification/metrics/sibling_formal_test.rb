# frozen_string_literal: true

require_relative "../lean/selector_replay"

def required(name:, count: 9) = name
def optional(count:, name: 8) = name
def positional(id, name:, count: nil) = name

lines = ["import SiblingFormal", "open Defaults Sigfactory.SiblingEntry",
         "def readSlot (p : Params) (pos : List Nat) (args : Packet) (n : Nat) : Option Nat :=",
         "  match bindArgs p ⟨pos, realize args (fun _ => n)⟩ with",
         "  | .error _ => none",
         "  | .ok frame => frame.kw.lookup 1"]
methods = { required: "⟨0, [], [(1, none), (2, some 9)]⟩",
            optional: "⟨0, [], [(2, none), (1, some 8)]⟩",
            positional: "⟨1, [], [(1, none), (2, some 0)]⟩" }
codes = { nil => 0, false => 1, "s" => 7, 8 => 8 }
counts = Hash.new(0)
methods.each do |name, params|
  [[], [3], [3, 4]].product(codes.keys, [nil, false, "s"]).each do |pos, value, sibling|
    [{ name: value, count: sibling }, { count: sibling, name: value }, { name: value },
     { count: sibling }, { name: value, extra: sibling }].each do |kwargs|
      packet = kwargs.map do |key, v|
        { name: "(1, some #{codes.fetch(v)})", count: "(2, none)", extra: "(3, none)" }.fetch(key)
      end
      expected = begin
        result = send(name, *pos, **kwargs)
        counts[:bound] += 1
        "(some #{codes.fetch(result)})"
      rescue ArgumentError
        counts[:rejected] += 1
        "none"
      end
      lines << "#guard readSlot #{params} #{pos.inspect} [#{packet.join(', ')}] #{codes.fetch(sibling)} == #{expected}"
    end
  end
end
SelectorReplay.verify(lines)
p counts
