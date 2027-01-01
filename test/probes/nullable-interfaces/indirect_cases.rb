# frozen_string_literal: true

box = <<~RUBY
  class Box
    def initialize(v)
      @v = v
      v.to_i
    end

    def read
      case @v
      when nil then nil
      else 1
      end
    end
  end
RUBY

signature = <<~RBS
  interface _Num
    def to_i: () -> Integer
  end
  interface _Other
    include _Num
  end
  type num = _Num
  type size = Integer
  type nested = num
  type choice[A = Integer] = A
RBS

CASES = { "choice" => "1", "nested" => "nil", "_Other" => "nil", "num" => "nil", "_Num" => "nil", "size" => "1" }.map do |type, value|
  text = signature + "class Box\n  def initialize: (#{type} v) -> void\nend\n"
  [type, { "box.rb" => box, "sig/box.rbs" => text }, "Box.new(#{value}).read", "Box#read"]
end
