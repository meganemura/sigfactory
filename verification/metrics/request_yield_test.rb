# frozen_string_literal: true

require_relative "request_yield"
require "tmpdir"
require "fileutils"

text = <<~RUBY
  def relay(client)
    client.request do |v|
      if v.is_a?(String)
        v, other = [false, nil]
      else
        yield v
      end
    end
  end
RUBY
def count(text)
  YieldScope.count(text, classifier: RequestYield)
end
raise unless count(text) == {conditional_input: 1}
raise unless count(text.sub("relay(client)", "relay(...)").sub("client.request", "delegate(...); client.request")) == {scope: 1}
["v = nil; yield v", "yield other", "yield v, v", "yield v; yield v"].each do |replacement|
  raise if count(text.sub("yield v", replacement))&.key?(:conditional_input)
end
raise unless count(text.sub("v, other = [false, nil]", "v = nil; redo")) == {retry: 1}

wrapper = Class.new
wrapper.class_eval(text)
lines = ["import YieldSplit", "open Sigfactory.YieldSplit"]
[0, 1, 2, 3].each do |size|
  ["x", 1].repeated_permutation(size) do |values|
    client = Object.new
    client.define_singleton_method(:request) { |&block| values.each(&block) }
    seen = []
    wrapper.new.relay(client) { seen << _1 }
    raise unless seen == values.grep(Integer)
    begin
      wrapper.new.relay(client)
      raise unless seen.empty?
    rescue LocalJumpError
      raise if seen.empty?
    end
    visits = values.map { _1 == 1 ? "⟨1,false,2⟩" : "⟨0,true,2⟩" }
    lines << "#guard emitted [#{visits.join(',')}] == #{seen.inspect}"
  end
end
Dir.mktmpdir do |dir|
  %w[YieldSource YieldOutput YieldBranch YieldSplit].each do |name|
    FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), dir)
  end
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "15 traces with and without an outer block checked"

# A single syntactic yield need not be the only route to the outer block.
class ForwardProbe
  def delegate(*) = yield :other
  def request = yield 1
  def relay(...)
    delegate(...)
    request { |v| yield v }
  end
end
values = []
ForwardProbe.new.relay { values << _1 }
raise unless values == [:other, 1]
