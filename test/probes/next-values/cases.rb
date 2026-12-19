# [name, source, run-time expression, target]: the type written for the target must hold the value.
# The checkers solve a block's type from the value its body ends with and do not read `next`,
# so a block that leaves by `next` gives a value the solved type may not hold.
SRC = <<~R
  class Q
    def map_value(c = true)
      v = [1].map do |x|
        next "s" if c
        x
      end
      v
    end
    def map_bare(c = true)
      v = [1].map do |x|
        next if c
        x
      end
      v
    end
    def map_tail(c = true) = [1].map { |x| next "s" if c; x }
    def then_value(c = true)
      v = 1.then do |x|
        next "s" if c
        x
      end
      v
    end
    def then_write(c = true)
      @then = 1.then do |x|
        next "s" if c
        x
      end
    end
    def then_read = @then
    def lambda_value(c = true)
      f = -> { next "s" if c; 1 }
      v = f.call
      v
    end
    def lambda_return(c = true)
      f = -> { return "s" if c; 1 }
      v = f.call
      v
    end
    def inner_value(c = true)
      v = [[1]].map { |a| a.map { |x| next "s" if c; x } }
      v
    end
    def passed(c = true)
      v = [1].map { |x| next "s" if c; x }
      take(v)
    end
    def block_return(c = true)
      [1].each { |x| return "s" if c }
      1
    end
    def map_kept
      v = [1].map { |x| x }
      v
    end
    def taken = @taken
    def select_control(c = true)
      v = [1].select { |x| next true if c; x > 0 }
      v
    end
    def map_control = [1].map { |x| x }
    def filter_value(c = true)
      v = [1].filter_map { |x| next "s" if c; x }
      v
    end
    def filter_bare(c = true)
      v = [1, 2].filter_map { |x| next if c && x == 1; x }
      v
    end
    def each_kept(c = true)
      v = [1].each { |x| next "s" if c; x }
      v
    end

    private

    def take(x)
      @taken = x
    end
  end
R
CASES = [
  ["NV1 next with a value through a local", SRC, "Q.new.map_value", "Q#map_value"],
  ["NV2 bare next gives nil", SRC, "Q.new.map_bare", "Q#map_bare"],
  ["NV3 next in a block that ends the def", SRC, "Q.new.map_tail", "Q#map_tail"],
  ["NV4 next through then", SRC, "Q.new.then_value", "Q#then_value"],
  ["NV5 next into an instance variable", SRC, "Q.new.tap(&:then_write).then_read", "Q#then_read"],
  ["NV6 next leaves a lambda", SRC, "Q.new.lambda_value", "Q#lambda_value"],
  ["NV7 return leaves a lambda", SRC, "Q.new.lambda_return", "Q#lambda_return"],
  ["NV8 next of an inner block", SRC, "Q.new.inner_value", "Q#inner_value"],
  ["NV9 next into a private parameter", SRC, "Q.new.tap(&:passed).taken", "Q#taken"],
  ["NV10 control: select keeps its type", SRC, "Q.new.select_control", "Q#select_control"],
  ["NV11 control: map with no next", SRC, "Q.new.map_control", "Q#map_control"],
  ["NV12 return from the def inside a block", SRC, "Q.new.block_return", "Q#block_return"],
  ["NV13 control: map with no next through a local", SRC, "Q.new.map_kept", "Q#map_kept"],
  ["NV14 each returns its receiver whatever its block gives", SRC, "Q.new.each_kept", "Q#each_kept"],
  ["NV15 next with a value in filter_map", SRC, "Q.new.filter_value", "Q#filter_value"],
  ["NV16 filter_map drops a bare next", SRC, "Q.new.filter_bare", "Q#filter_bare"]
].freeze
