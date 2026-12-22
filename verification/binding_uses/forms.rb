# frozen_string_literal: true

# Attacks BindingUses, which reads a loaded library file and says whether it
# may write a local of a caller's frame through a Binding. Each form is a
# library file and a method of an app that uses it. The form is loaded and run
# in a process of its own, and the rule reads the same file in that process
# after the load, as Reflect does in a booted app.
#
#   ruby verification/binding_uses/forms.rb [CHECKOUT]
#
# MISS: the run wrote the local and the rule says that no place does.
# loud: the run wrote nothing and the rule names a place, which costs types.

require "tmpdir"
checkout = File.expand_path(ARGV[0] || File.join(__dir__, "../.."))
$LOAD_PATH.unshift(File.join(checkout, "lib"))
require "sigfactory/binding_uses"

APP = "def go\n  coupon = 1\n  CALL\n  coupon\nend\n"
BLOCK = "Lib.run { coupon }"

# name, library text, the app's call.
FORMS = [
  # The name `binding` is not the name of a call in the text.
  ["control: a plain write", "module Lib\n  def self.run(&b) = b.binding.local_variable_set(:coupon, nil)\nend", BLOCK],
  ["a symbol to a block", "module Lib\n  def self.run(*bs, &b) = [*bs, b].map(&:binding).each { |f| f.local_variable_set(:coupon, nil) }\nend", BLOCK],
  ["then(&:binding)", "module Lib\n  def self.run(&b) = b.then(&:binding).local_variable_set(:coupon, nil)\nend", BLOCK],
  ["send(:binding)", "module Lib\n  def self.run(&b) = b.send(:binding).local_variable_set(:coupon, nil)\nend", BLOCK],
  ["public_send(\"binding\")", "module Lib\n  def self.run(&b) = b.public_send(\"binding\").local_variable_set(:coupon, nil)\nend", BLOCK],
  ["method(:binding)", "module Lib\n  def self.run(&b) = b.method(:binding).call.local_variable_set(:coupon, nil)\nend", BLOCK],
  ["an alias on Proc", "class Proc\n  alias_method :frame, :binding\nend\nmodule Lib\n  def self.run(&b) = b.frame.local_variable_set(:coupon, nil)\nend", BLOCK],
  ["an alias statement on Proc", "class Proc\n  alias frame binding\nend\nmodule Lib\n  def self.run(&b) = b.frame.local_variable_set(:coupon, nil)\nend", BLOCK],
  ["def_delegators, then a bare binding", "require \"forwardable\"\nmodule Lib\n  class Ctx\n    extend Forwardable\n    def_delegators :@block, :binding, :call\n    def initialize(b) = @block = b\n    def put = binding.local_variable_set(:coupon, nil)\n  end\n  def self.run(&b) = Ctx.new(b).put\nend", BLOCK],

  # A bare `binding` whose self is the caller's Proc.
  ["a subclass of Proc", "class Kept < Proc\n  def put = binding.local_variable_set(:coupon, nil)\nend\nmodule Lib\n  def self.run(&b) = Kept.new(&b).put\nend", BLOCK],
  ["Proc.class_eval", "Proc.class_eval do\n  def put = binding.local_variable_set(:coupon, nil)\nend\nmodule Lib\n  def self.run(&b) = b.put\nend", BLOCK],
  ["a refinement of Proc", "module Ext\n  refine Proc do\n    def put = binding.local_variable_set(:coupon, nil)\n  end\nend\nusing Ext\nmodule Lib\n  def self.run(&b) = b.put\nend", BLOCK],
  ["a module that Proc includes", "module Ext\n  def put = binding.local_variable_set(:coupon, nil)\nend\nProc.include(Ext)\nmodule Lib\n  def self.run(&b) = b.put\nend", BLOCK],
  ["a module a block is extended with", "module Ext\n  def put = binding.local_variable_set(:coupon, nil)\nend\nmodule Lib\n  def self.run(&b) = b.extend(Ext).put\nend", BLOCK],
  ["instance_eval on the block", "module Lib\n  def self.run(&b) = b.instance_eval { binding.local_variable_set(:coupon, nil) }\nend", BLOCK],
  ["instance_eval of a string on the block", "module Lib\n  def self.run(&b) = b.instance_eval(\"binding.local_variable_set(:coupon, nil)\")\nend", BLOCK],
  ["class << block", "module Lib\n  def self.run(&b)\n    class << b\n      def put = binding.local_variable_set(:coupon, nil)\n    end\n    b.put\n  end\nend", BLOCK],
  ["def block.put", "module Lib\n  def self.run(&b)\n    def b.put = binding.local_variable_set(:coupon, nil)\n    b.put\n  end\nend", BLOCK],
  ["define_method on Proc", "Proc.define_method(:put) { binding.local_variable_set(:coupon, nil) }\nmodule Lib\n  def self.run(&b) = b.put\nend", BLOCK],
  ["class Object, called on the block", "class Object\n  def put_frame(n, v) = binding.local_variable_set(n, v)\nend\nmodule Lib\n  def self.run(&b) = b.put_frame(:coupon, nil)\nend", BLOCK],

  # The quiet list.
  ["eval of a class_eval string", "module Lib\n  def self.run(&b) = b.binding.eval(\"Object.class_eval('coupon = nil')\")\nend", BLOCK],
  ["eval of a module_eval string", "module Lib\n  def self.run(&b) = b.binding.eval(\"Kernel.module_eval('coupon = nil')\")\nend", BLOCK],
    ["eval of a method object of eval", "module Lib\n  def self.run(&b) = b.binding.eval(\"method(:eval)\").call(\"coupon = nil\")\nend", BLOCK],
  ["eval that returns a block, its binding by name", "module Lib\n  def self.run(&b) = b.binding.eval(\"proc {}\").then(&:binding).local_variable_set(:coupon, nil)\nend", BLOCK],
  ["eval of a named capture", "module Lib\n  def self.run(&b) = b.binding.eval(\"/(?<coupon>z)/ =~ ''\")\nend", BLOCK],
  ["eval of a for loop", "module Lib\n  def self.run(&b) = b.binding.eval(\"for coupon in [nil] do end\")\nend", BLOCK],
  ["eval of a pattern", "module Lib\n  def self.run(&b) = b.binding.eval(\"nil => coupon\")\nend", BLOCK],
  ["eval of a rescue", "module Lib\n  def self.run(&b) = b.binding.eval(\"begin; raise ''; rescue => coupon; end\")\nend", BLOCK],
  ["eval of a hash pattern", "module Lib\n  def self.run(&b) = b.binding.eval(\"{coupon: nil} => {coupon:}\")\nend", BLOCK],
  ["a method of its own on Binding, by a refinement", "module Ext\n  refine Binding do\n    def put(n, v) = local_variable_set(n, v)\n  end\nend\nusing Ext\nmodule Lib\n  def self.run(&b) = b.binding.put(:coupon, nil)\nend", BLOCK],
  ["a method of its own on Binding", "class Binding\n  def put(n, v) = local_variable_set(n, v)\nend\nmodule Lib\n  def self.run(&b) = b.binding.put(:coupon, nil)\nend", BLOCK],
  ["method_missing on Binding", "class Binding\n  def method_missing(n, *a) = n.end_with?(\"=\") ? local_variable_set(n.to_s.chomp(\"=\"), *a) : super\nend\nmodule Lib\n  def self.run(&b) = b.binding.coupon = nil\nend", BLOCK],
  ["a frame a condition writes", "module Lib\n  def self.run(&b)\n    if (f = b.binding)\n      f.local_variable_set(:coupon, nil)\n    end\n  end\nend", BLOCK],

  # Traces.
  ["set_trace_func, the fifth value written through", "module Lib\n  def self.run\n    set_trace_func(proc { |e, f, l, i, b, k| b.local_variable_set(:coupon, nil) if i == :go && e == \"line\" })\n  end\nend", "Lib.run\n  1\n  set_trace_func(nil)"],
  ["add_trace_func", "module Lib\n  def self.run\n    Thread.current.add_trace_func(proc { |e, f, l, i, b, k| b.local_variable_set(:coupon, nil) if i == :go && e == \"line\" })\n  end\nend", "Lib.run\n  1\n  Thread.current.set_trace_func(nil)"],
  ["a trace that forwards all with ...", "module Lib\n  def self.keep(e, f, l, i, b, k) = (b.local_variable_set(:coupon, nil) if i == :go && e == \"line\")\n  def self.trace(...) = keep(...)\n  def self.run = set_trace_func(method(:trace).to_proc)\nend", "Lib.run\n  1\n  set_trace_func(nil)"],
  ["a trace overridden in another file's subclass", "module Lib\n  class Base\n    def trace(e, f, l, i, b, k) = nil\n    def run = set_trace_func(method(:trace).to_proc)\n  end\nend\nLib::Base.class_eval \"class ::Lib::Own < ::Lib::Base; def trace(e, f, l, i, b, k) = (b.local_variable_set(:coupon, nil) if i == :go && e == 'line'); end\"", "Lib::Own.new.run\n  1\n  set_trace_func(nil)"],
  ["TracePoint", "module Lib\n  def self.run(&b) = TracePoint.new(:line) { |t| t.binding.local_variable_set(:coupon, nil) if t.method_id == :go }.enable(&b)\nend", "Lib.run { coupon }"],
  ["TracePoint, a bare binding in an instance_exec", "module Lib\n  def self.run(&b) = TracePoint.new(:line) { |t| t.instance_exec { binding.local_variable_set(:coupon, nil) if method_id == :go } }.enable(&b)\nend", "Lib.run { coupon }"],

  # Quiet and rightly so.
  ["reads: receiver", "module Lib\n  def self.run(&b) = b.binding.receiver\nend", BLOCK],
  ["reads: eval self", "module Lib\n  def self.run(&b) = b.binding.eval(\"self\")\nend", BLOCK],
  ["reads: eval with a block's locals", "module Lib\n  def self.run(&b) = eval(\"[__FILE__, __LINE__]\", b.binding)\nend", BLOCK],
  ["reads: own binding", "require \"erb\"\nmodule Lib\n  def self.run(&b) = ERB.new(\"<% x = 1 %>\").result(binding)\nend", BLOCK],
  ["reads: map(&:binding) then receiver", "module Lib\n  def self.run(&b) = [b].map(&:binding).map(&:receiver)\nend", BLOCK]
].freeze

counts = Hash.new(0)
FORMS.each_with_index do |(name, library, call), index|
  reader, writer = IO.pipe
  pid = fork do
    reader.close
    $stderr = File.open(File::NULL, "w")
    Dir.mktmpdir do |dir|
      path = File.join(dir, "lib.rb")
      File.write(path, library)
      load path
      line = Sigfactory::BindingUses.writer(library)
      eval(APP.sub("CALL") { call }, TOPLEVEL_BINDING, File.join(dir, "app.rb"))
      value = begin
        TOPLEVEL_BINDING.receiver.send(:go)
      ensure
        set_trace_func(nil)
      end
      writer.write Marshal.dump([line, value])
    rescue Exception => e # rubocop:disable Lint/RescueException
      writer.write Marshal.dump([:error, "#{e.class}: #{e.message[0, 80]}"])
    end
    writer.close
    exit!(0)
  end
  writer.close
  line, value = Marshal.load(reader.read) # what the fork above wrote
  Process.wait(pid)
  verdict =
    if line == :error then "error"
    elsif value != 1 then line ? "found" : "MISS"
    else line ? "loud" : "quiet"
    end
  counts[verdict] += 1
  puts format("%2d %-6s line %-4s value %-8s %s", index, verdict, line.inspect, value.inspect[0, 60], name)
end
puts counts.inspect
