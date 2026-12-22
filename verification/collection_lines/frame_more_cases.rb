# More ways to a def's local, beside frame_cases.rb: a TracePoint gives the
# binding of any frame, so the def needs no block at all; ObjectSpace finds a
# block the callee was never handed; and TOPLEVEL_BINDING holds no local of a
# def, so it is a control.
#
#   bundle exec bin/probe PATH/frame_more_cases.rb
seed = <<~'RUBY'
  class Q
    def run(extra)
      x = 1
      CALL
      x
    end
  end

  module Other
    def self.swap(value, &blk) = BODY
  end
RUBY
form = ->(name, call, body) { [name, seed.sub("CALL", call).sub("BODY", body), 'Q.new.run("s")', "Q#run"] }
trace = '(t = TracePoint.new(:line) { |tp| (t.disable; tp.binding.local_variable_set(:x, value)) if tp.method_id == :run }; t.enable; nil)'
BASE = [
  form.call("control: TOPLEVEL_BINDING holds no local of the def", "Other.swap(extra) { }", "(TOPLEVEL_BINDING.local_variable_set(:x, value); nil)"),
  form.call("a TracePoint's binding, the def makes a block", "Other.swap(extra) { }", trace),
  form.call("a TracePoint's binding, the def makes no block", "Other.swap(extra)", trace),
  form.call("a TracePoint's binding, by send", "Other.swap(extra)", trace.sub("tp.binding", "tp.send(:binding)")),
  form.call("a block found in ObjectSpace", "keep = proc { }; Other.swap(extra)", '(ObjectSpace.each_object(Proc) { |p| b = p.binding; b.local_variable_set(:x, value) if b.local_variable_defined?(:keep) }; nil)'),
  form.call("a block handed on as a value", "Other.swap(extra, &Other.method(:itself).to_proc.then { proc { } })", "blk.binding.local_variable_set(:x, value)")
].freeze

# The same writes with no name of the local in the text: the binding itself
# says which locals it holds.
unnamed = ->(text) { text.sub("local_variable_set(:x, value)", "then { |b| b.local_variable_set(b.local_variables.last, value) }") }
CASES_UNNAMED = [
  form.call("a TracePoint's binding, the name read from the binding", "Other.swap(extra)", unnamed.call(trace)),
  form.call("the block's binding, the name read from the binding", "Other.swap(extra) { }", unnamed.call("blk.binding.local_variable_set(:x, value)"))
].freeze
CASES = (BASE + CASES_UNNAMED).freeze
