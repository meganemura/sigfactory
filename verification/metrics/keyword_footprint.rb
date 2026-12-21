# frozen_string_literal: true

require_relative "../lean/selector_replay"

module KeywordFootprint
  class Convert
    def initialize(target)
      @target = target
    end

    def to_i
      @target.delete(:key)
      1
    end
  end

  def self.check
    lines = ["import KeywordFootprint", "open Sigfactory.KeywordFootprint"]
    [false, true].repeated_permutation(2) do |captures, back_edge|
      outer = { key: nil }
      separate = { key: nil }
      converter = Convert.new(back_edge ? outer : separate)
      items = [converter]
      callback = captures ? -> { outer.delete(:key) } : -> { separate.delete(:key) }
      items.each_index do |i|
        callback.call
        items[i] = items[i].to_i
      end
      # 1 outer, 2 items, 3 converter, 4 callback, 5 separate.
      edges = "[(2,3),(3,#{back_edge ? 1 : 5}),(4,#{captures ? 1 : 5})]"
      lines << "#guard isolated [2,4] #{edges} [2,3,4,5] 1 == #{outer.key?(:key)}"
    end
    lines << "#guard !isolated [1] [] [2,3] 1"
    lines << "#guard isolated [2] [(2,3),(3,2)] [2,3] 1"
    SelectorReplay.verify(lines)
    puts "4 capture and back-reference cases plus 2 graph controls passed"
  end
end

KeywordFootprint.check if $PROGRAM_NAME == __FILE__
