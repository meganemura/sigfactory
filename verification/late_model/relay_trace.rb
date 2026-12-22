# Run from the Needs checkout with bundle exec ruby -Ilib PATH.
require_relative "needs_depth"
require "open3"

# Closed fixture grammar only. Match every body, including skipped branches.
def graph(source)
  ast = Prism.parse(source)
  raise unless ast.success?
  klass, *extra = ast.value.statements.body
  raise unless extra.empty? && klass.is_a?(Prism::ClassNode) && klass.constant_path.slice == "Relay"
  defs = klass.body.body.sort_by { |d| Integer(d.name.to_s.delete_prefix("pass")) }
  defs.each_with_index.map do |d, i|
    raise unless d.name == :"pass#{i}" && d.parameters.slice == "x, n" && !d.receiver
    case d.body.slice
    when "pass#{i+1}(x, n)" then "[.forward #{i+1}]"
    when "x.title", "n > 0 ? (x.title; pass0(x, n-1)) : x.title" then "[.ask]"
    when "n > 0 ? pass0(x, n-1) : x.title" then "[.forward 0, .ask]"
    when "n == 1 ? :ok : (n > 0 ? pass0(x, n-1) : x.title)" then "[.skip, .forward 0, .ask]"
    when "n > 0 ? pass0(x, n-1) : :ok" then "[.forward 0, .skip]"
    else raise "unsupported fixture"
    end
  end
end

proof = File.read(File.join(__dir__, "RecursiveNeeds.lean")) + "\nopen RecursiveNeeds\n"
total = 0
[:straight, :seeded, :base_only, :bypass, :bypass_observed, :free].product([1, 9, 10, 11, 20], [false, true]).each do |kind, depth, reverse|
  observed_only = kind == :bypass_observed
  source = relay_source(depth, reverse, observed_only ? :bypass : kind)
  rows = graph(source)
  scope = Module.new
  scope.module_eval(source)
  obj = scope.const_get(:Relay).new
  path = []
  asked = false
  value = Object.new
  value.define_singleton_method(:title) { asked = true; :ok }
  tracer = TracePoint.new(:call) do |event|
    next if asked || !event.self.equal?(obj)
    raise unless event.binding.local_variable_get(:x).equal?(value)
    path << Integer(event.method_id.to_s.delete_prefix("pass"))
  end
  raise unless tracer.enable { obj.pass0(value, observed_only ? 0 : 2) } == :ok
  raise unless path.shift == 0 && asked == ![:free, :bypass].include?(kind)
  proof << "example : accept [#{rows.join(',')}] #{rows.each_index.to_a} 0 #{path} = #{asked && !observed_only} := by decide\n"
  total += 1
end
output, status = Open3.capture2e("lean", "--stdin", stdin_data: proof, chdir: File.expand_path("../lean", __dir__))
abort output unless status.success?
puts "#{total} graph and trace comparisons passed"
