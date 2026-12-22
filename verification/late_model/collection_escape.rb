# frozen_string_literal: true
# Compare bin/probe -j 2 with and without --env SIGFACTORY_RESULT_FLOW=1.

# frozen_string_literal: true
aliases = {
  branch: ["a = flag ? x : y", "a[0] &&= extra"],
  copied: ["a = x.dup", "a[0] &&= extra"],
  rebound: ["a = x; a = y", "a[0] &&= extra"],
  retained: ["a = x; b = a; a = y", "b[0] &&= extra"],
  unrelated: ["a = y", "a[0] &&= extra"],
  nested: ["a = [x, y].dup", "a.first[0] &&= extra"],
  sliced: ["a = [x, y].first(1)", "a.first[0] &&= extra"],
  reverse: ["a = [y, x].reverse", "a.first[0] &&= extra"],
  deep: ["a = [x.dup, y.dup]", "a.first[0] &&= extra"],
  element: ["a = [x, y].first", "a[0] &&= extra"]
}.map do |name,(bind,write)|
  src = <<~SRC
    class Box
      def read(flag, extra)
        x = [1, 2]
        y = [3, 4]
        #{bind}
        #{write}
        x.first
      end
    end
  SRC
  [name.to_s,src,"Box.new.read(true, 's')","Box#read"]
end

# frozen_string_literal: true
nested = {
  array: ["a = [flag ? x : y]", "a.first[0] = extra"],
  hash: ["a = {z: flag ? x : y}", "a[:z][0] = extra"],
  grouped: ["a = [(x)]", "a.first[0] = extra"],
  shallow: ["a = [flag ? x : y].dup", "a.first[0] = extra"],
  no_x: ["a = [flag ? y : y]", "a.first[0] = extra"],
  known: ["a = [x]", "a.first[0] = extra"]
}.map do |name,(bind,write)|
  src = <<~SRC
    class Box
      def read(flag, extra)
        x = [1, 2]
        y = [3, 4]
        #{bind}
        #{write}
        x.first
      end
    end
  SRC
  [name.to_s,src,"Box.new.read(true, 's')","Box#read"]
end

CASES = aliases + nested
if $PROGRAM_NAME == __FILE__
  CASES.each do |name, src, expr, _|
    eval(src)
    expected = %w[copied rebound unrelated deep no_x].include?(name) ? 1 : "s"
    abort name unless eval(expr) == expected
  end
end
