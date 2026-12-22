# frozen_string_literal: true

# Methods that a Proc answers and that take a bare `binding`, which is then
# the frame of the caller's block. Two readers answer for each library text
# once it is loaded, as Reflect does in a booted app:
#
#   text    BindingUses, given the names of what a Proc's methods come from,
#           as Reflect gives them in a booted app
#   methods the methods themselves: each one that Proc or a class below it
#           answers, read where `source_location` says it was written
#
#   ruby verification/binding_uses/proc_methods.rb [CHECKOUT]
#
# MISS: the run wrote the local and the reader names no place.
require "tmpdir"
checkout = File.expand_path(ARGV[0] || File.join(__dir__, "../.."))
$LOAD_PATH.unshift(File.join(checkout, "lib"))
require "prism"
require "sigfactory/binding_uses"

PUT = "binding.local_variable_set(:coupon, nil)"
RUN = "module Lib\n  def self.run(&b) = b.put\nend\n"

FORMS = {
  "control: def in class Proc" => "class Proc\n  def put = #{PUT}\nend\n#{RUN}",
  "control: a method that takes none" => "class Proc\n  def put = 1\nend\n#{RUN}",
  "control: binding on another class" => "module Lib\n  class Ctx\n    def put = #{PUT}\n  end\n  def self.run(&b) = b.call\nend\n",
  "a string to class_eval" => "Proc.class_eval \"def put = #{PUT}\"\n#{RUN}",
  "a string to class_eval, with its place" => "Proc.class_eval <<~CODE, __FILE__, __LINE__ + 1\n  def put = #{PUT}\nCODE\n#{RUN}",
  "a class in a loop variable" => "[Proc, Method].each do |type|\n  type.class_eval { def put = #{PUT} }\nend\n#{RUN}",
  "the hook of a mixed-in module" => "module Ext\n  def self.included(base)\n    base.class_eval { def put = #{PUT} }\n  end\nend\nProc.include(Ext)\n#{RUN}",
  "send of define_method" => "Proc.send(:define_method, :put) { #{PUT} }\n#{RUN}",
  "Module.new in a constant" => "Ext = Module.new do\n  def put = #{PUT}\nend\nProc.include(Ext)\n#{RUN}",
  "a module with no name" => "Proc.include(Module.new { def put = #{PUT} })\n#{RUN}",
  "Class.new(Proc)" => "Kept = Class.new(Proc) do\n  def put = #{PUT}\nend\nmodule Lib\n  def self.run(&b) = Kept.new(&b).put\nend\n",
  "a class under another name" => "Block = Proc\nclass Block\n  def put = #{PUT}\nend\n#{RUN}",
  "a path through Object" => "class Object::Proc\n  def put = #{PUT}\nend\n#{RUN}",
  "a method object bound to it" => "module Ext\n  def put = #{PUT}\nend\nmodule Lib\n  def self.run(&b) = Ext.instance_method(:put).bind_call(b)\nend\n",
  "a method of its singleton class" => "module Lib\n  def self.run(&b)\n    b.define_singleton_method(:put) { #{PUT} }\n    b.put\n  end\nend\n"
}.freeze

# What the methods themselves say.
def self.from_methods
  owners = ObjectSpace.each_object(Proc.singleton_class).flat_map(&:ancestors).uniq
  trees = {}
  owners.each do |owner|
    (owner.instance_methods(false) + owner.private_instance_methods(false)).each do |name|
      file, line = owner.instance_method(name).source_location
      next if file.nil? || file.start_with?("<internal:")
      return "#{owner}##{name} at #{file}" unless File.file?(file)

      tree = trees[file] ||= Prism.parse_file(file).value
      found = tree.breadth_first_search { |n| (n.is_a?(Prism::DefNode) || n.is_a?(Prism::BlockNode) || n.is_a?(Prism::LambdaNode)) && n.location.start_line == line }
      # A text that made the method from a string says no def on that line.
      return "#{owner}##{name} is not on its line" if found.nil?
      return "#{owner}##{name}" if found.breadth_first_search { |n| n.is_a?(Prism::CallNode) && n.name == :binding && (n.receiver.nil? || n.receiver.is_a?(Prism::SelfNode)) }
    end
  end
  nil
end

counts = Hash.new(0)
Dir.mktmpdir do |dir|
  FORMS.each_with_index do |(name, text), at|
    file = File.join(dir, "lib#{at}.rb")
    File.write(file, text)
    reader, writer = IO.pipe
    pid = fork do
      reader.close
      load file
      # Reflect asks before any code of the app has made a block.
      procs = ObjectSpace.each_object(Proc.singleton_class).flat_map(&:ancestors).uniq.filter_map(&:name)
      said = [Sigfactory::BindingUses.writer(text, procs: procs), TOPLEVEL_BINDING.receiver.from_methods]
      eval("def self.go\n  coupon = 1\n  Lib.run { coupon }\n  coupon\nend", TOPLEVEL_BINDING)
      writer.write(Marshal.dump([TOPLEVEL_BINDING.receiver.go.nil?, *said]))
      exit!(0)
    end
    writer.close
    wrote, by_text, by_methods = Marshal.load(reader.read) # rubocop:disable Security/MarshalLoad
    Process.wait(pid)
    said = [by_text, by_methods].map { |answer| answer ? "seen" : wrote ? "MISS" : "quiet" }
    said.each_with_index { |word, which| counts[[which, word]] += 1 }
    puts "#{name.ljust(42)} #{wrote ? "wrote" : "kept "}  text #{said[0].ljust(6)} methods #{said[1].ljust(6)} #{by_methods&.sub(dir, "")}"
  end
end
puts "\nMISS: text #{counts[[0, "MISS"]]}, methods #{counts[[1, "MISS"]]} of #{FORMS.size}"
