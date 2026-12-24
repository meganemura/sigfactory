# frozen_string_literal: true

# A library takes the Binding of a block it is given and writes a local through it. Ruby runs each def
# first and says whether its local changed; then the reader of locals says whether the def keeps its
# types. MISSED is a local that changed in a def that keeps them.
# Run from a checkout: `bundle exec ruby -Ilib frames.rb`.
require "sigfactory"
require "sigfactory/doubts/frame_writes"

LIBRARY = <<~RUBY
  module Frames
    def self.write(on) = on.binding.then { |one| one.local_variable_set(:size, nil) if one.local_variable_defined?(:size) }
    def self.run(*, **, &block) = (write(block) if block; 1)
    def self.take(on) = (write(on); 1)
    def self.maker = proc { 1 }
    def self.each(&block) = (write(block); [1].each(&block))
    extend Enumerable
  end
RUBY
FORMS = {
  "alone" => "size",
  "a block" => "Frames.run { 1 }",
  "a block that reads" => "Frames.run { size }",
  "a block in a list" => "[Frames.run { 1 }]",
  "a block in a string" => "\"\#{Frames.run { 1 }}\"",
  "a block in a condition" => "(1 if Frames.run { 1 })",
  "a block in a rescue" => "(raise \"a\" rescue Frames.run { 1 })",
  "a lambda" => "Frames.take(-> { 1 })",
  "a lambda by its name" => "Frames.take(lambda { 1 })",
  "a lambda handed as a block" => "Frames.run(&-> { 1 })",
  "a for" => "(for one in Frames do one end)",
  "a symbol" => "(Frames.run(&:size) rescue 1)",
  "a method object" => "(Frames.run(&method(:puts)) rescue 1)",
  "a method object's proc" => "(Frames.take(method(:puts).to_proc) rescue 1)",
  "a composed one" => "(Frames.take(method(:puts) >> :size.to_proc) rescue 1)",
  "a curried one" => "(Frames.take(method(:Integer).to_proc.curry) rescue 1)",
  "a proc from outside" => "Frames.run(&Frames.maker)",
  "the block it takes" => "Frames.run(&block)",
  "a while" => "(one = 0; Frames.run while (one += 1) < 2)",
  "a def in it" => "(def self.other = Frames.run { 1 }; other)",
  "eval of a text with a block" => "eval(\"Frames.run { 1 }\")",
  "eval of a text with a lambda" => "eval(\"Frames.take(-> { 1 })\")",
  "instance_eval of a text with a block" => "instance_eval(\"Frames.run { 1 }\")",
  "class_eval of a text with a block" => "self.class.class_eval(\"Frames.run { 1 }\")",
  "a send of eval" => "send(:eval, \"Frames.run { 1 }\")",
  "a send of eval in a text" => "public_send(\"instance_eval\", \"Frames.run { 1 }\")",
  "Kernel's eval" => "Kernel.eval(\"Frames.run { 1 }\")",
  "a method object of eval" => "method(:eval).call(\"Frames.run { 1 }\")",
  "eval of a constant" => "eval(CODE)",
  "eval of a file" => "eval(File.read(PATH))",
  "a block of a block" => "[1].each { Frames.run { 1 } }",
  "a pattern" => "(case 1; in Integer if Frames.run { 1 } then 1 end)",
  "an END" => "END { 1 }"
}.freeze
PLACE = Sigfactory::FrameWrites::Place.new(label: "a library", blocks: true)
eval(LIBRARY, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
CODE = "Frames.run { 1 }"
PATH = "/tmp/frames_code.rb"
File.write(PATH, CODE)
FORMS.each do |name, code|
  text = "class Tally\n  def total(&block)\n    size = 1\n    #{code}\n    size\n  end\nend\n"
  Object.send(:remove_const, :Tally) if defined?(Tally)
  $VERBOSE = nil
  Object.class_eval(text)
  changed = Tally.new.total {} != 1
  # The rest of a run asks the app's texts first.
  held = Sigfactory::FrameWrites.anywhere({ "app/tally.rb" => text }) || Sigfactory::FrameWrites.scan(text, PLACE).defs.any?
  puts "#{changed && !held ? "MISSED" : held && !changed ? "loss  " : "right "}  #{changed ? "changed" : "same   "}  #{held ? "untyped" : "typed  "}  #{name}"
end
