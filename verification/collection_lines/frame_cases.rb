# A local of a def that hands a block on can be written by the method that
# takes the block, through the block's binding, with no node in the def that
# names the write. Where the callee spells `binding` as a call, the type of
# what the def then stores is withheld. These cases reach the same method by
# its name as an argument.
#
#   bundle exec bin/probe PATH/frame_cases.rb
seed = <<~'RUBY'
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
read = 'q = Q.new; q.run("s"); q.get'
form = ->(name, body) { [name, seed.sub("BODY") { body }, read] }

CASES = [
  form.call("control: the callee leaves the block alone", "value"),
  form.call("control: binding as a call", "blk.binding.local_variable_set(:x, value)"),
  form.call("control: eval on the binding", 'blk.binding.eval("x = #{value.inspect}")'),
  form.call("send(:binding)", "blk.send(:binding).local_variable_set(:x, value)"),
  form.call("public_send(:binding)", "blk.public_send(:binding).local_variable_set(:x, value)"),
  form.call("the name as a proc", ":binding.to_proc.call(blk).local_variable_set(:x, value)")
].freeze
