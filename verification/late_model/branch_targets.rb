# frozen_string_literal: true

# Each receiver evaluates to x on the observed path except the last control.
targets = ["(flag ? x : y)", "(if flag then x else y end)", "(flag && x)", "(nil || x)", "(x || y)", "(begin; x; end)", "(flag ? y : x)", "(flag ? y : y)"].map do |receiver|
  src = <<~SRC
    class Box
      def read(flag, extra)
        x = [1, 2]
        y = [3, 4]
        #{receiver}[0], _other = extra, 1
        x.first
      end
    end
  SRC
  [receiver, src, "Box.new.read(#{receiver != "(flag ? y : x)"}, 's')", "Box#read"]
end

writes = ["[0] = extra", ".replace([extra])", ".unshift(extra)", "[0] &&= extra"].map do |write|
  src = <<~SRC
    class Box
      def read(flag, extra)
        x = [1, 2]
        y = [3, 4]
        (flag ? x : y)#{write}
        x.first
      end
    end
  SRC
  [write, src, "Box.new.read(true, 's')", "Box#read"]
end
CASES = targets + writes
CASES.each { |name,src,expr,_| eval(src); p [name,eval(expr)] } if __FILE__ == $0
