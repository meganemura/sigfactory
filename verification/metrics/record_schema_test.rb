# frozen_string_literal: true

require_relative "../lean/selector_replay"

lines = ["import RecordSchema", "open Sigfactory.RecordSchema"]
names = { merge: "merge", fetch: "fetch", :[] => "lookup" }
cases = {
  ".lookup 0" => ->(h) { h.merge(x: h[:x]) },
  ".fetch 0 (.lookup 1)" => ->(h) { h.merge(x: h.fetch(:x) { h[:y] }) },
  ".fetch 0 (.fetch 1 (.lookup 0))" => ->(h) { h.merge(x: h.fetch(:x) { h.fetch(:y) { h[:x] } }) }
}
cells = { "none" => {}, "(some 0)" => { x: nil }, "(some 1)" => { x: 1 } }
cells.keys.repeated_permutation(2) do |a, b|
  h = cells.fetch(a).merge(cells.fetch(b).transform_keys { :y })
  env = "(fun i => if i == 0 then #{a} else #{b})"
  cases.each do |source, run|
    calls = []
    trace = TracePoint.new(:c_call) { |e| calls << names.fetch(e.method_id) if e.self.equal?(h) }
    result = trace.enable { run.call(h) }
    probe = h.dup
    def probe.default(_k) = 42
    calls << "defaultMethod" if run.call(probe) != result
    configured = h.dup
    configured.default = 42
    calls << "nilDefault" if run.call(configured) != result
    %w[merge fetch lookup defaultMethod nilDefault].each do |name|
      facts = "(fun n => if n = .#{name} then none else some 1)"
      lines << "#guard accepts #{facts} #{env} (#{source}) == #{!calls.include?(name)}"
    end
  end
end
SelectorReplay.verify(lines)
puts "27 Ruby paths and 135 evidence deletions passed"
