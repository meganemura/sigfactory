# A local of a def that hands a block on can be written by the method that
# takes the block, through the block's binding, with no node in the def that
# names the write. In each case `run` holds `x = 1`, hands a block to
# `Other.swap`, and then gives `x` back or stores it; the cases differ in how
# `swap` reaches the binding. The controls are a callee that leaves the block
# alone, and an eval on the binding, which is held for the string it runs.
#
#   bundle exec bin/probe PATH/frame_cases.rb
result = <<~'RUBY'
  class Q
    def run(extra)
      x = 1
      Other.swap(extra) { }
      x
    end
  end

  module Other
    def self.swap(value, &blk) = BODY
  end
RUBY
stored = <<~'RUBY'
  class Q
    def get = @v

    def run(extra)
      x = 1
      Other.swap(extra) { }
      @v = x
      nil
    end
  end

  module Other
    def self.swap(value, &blk) = BODY
  end
RUBY
FORMS = {
  "control: the callee leaves the block alone" => "value",
  "control: eval on the binding" => 'blk.binding.eval("x = #{value.inspect}")',
  "binding as a call" => "blk.binding.local_variable_set(:x, value)",
  "send(:binding)" => "blk.send(:binding).local_variable_set(:x, value)",
  "public_send(:binding)" => "blk.public_send(:binding).local_variable_set(:x, value)",
  "the name as a proc" => ":binding.to_proc.call(blk).local_variable_set(:x, value)"
}.freeze

CASES = FORMS.flat_map do |name, body|
  [
    ["result, #{name}", result.sub("BODY") { body }, 'Q.new.run("s")', "Q#run"],
    ["stored, #{name}", stored.sub("BODY") { body }, 'q = Q.new; q.run("s"); q.get', "Q#get"]
  ]
end.freeze
