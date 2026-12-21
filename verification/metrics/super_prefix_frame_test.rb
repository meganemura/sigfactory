# frozen_string_literal: true

require_relative "super_prefix_frame"

module SuperPrefixFrameTest
  class Parent
    def read(arg) = arg || @field
  end

  class Old < Parent
    def read(arg)
      @field = "old"
      super
    end
  end

  class Fresh < Parent
    def read(arg)
      @field = "fresh"
      super
    end
  end

  def self.check
    cases = [[nil, ".nil_"], [false, ".false_"], [0, ".other 0"], ["", ".string 3"]]
    lines = ["import SuperPrefixFrame", "open Sigfactory.SuperPrefixFrame Sigfactory.SuperResult",
             "def body : Nat → Body | 0 => .fallback 0 | _ => .terminal 1"]
    cases.each_with_index do |(arg, term), i|
      a = Old.new
      b = Fresh.new
      same = a.read(arg) == b.read(arg)
      raise if a.instance_variable_get(:@field) == b.instance_variable_get(:@field)
      lines << "def s#{i} : Frame := ⟨#{term}, fun _ => .nil_, [], false⟩"
      lines << "def r#{i} (n : Nat) := (store s#{i} 0 n).bind fun f => run body (env f) [.body 0, .body 1]"
      lines << "#guard (r#{i} 1 == r#{i} 2) == #{same}"
    end
    begin
      Old.new.freeze.read(true)
      raise "expected failed write"
    rescue FrozenError
      lines << "#guard (store {s0 with frozen := true} 0 1).isNone"
    end
    SelectorReplay.verify(lines)
    puts "4 read cases and frozen refusal passed"
  end
end

SuperPrefixFrameTest.check if $PROGRAM_NAME == __FILE__
