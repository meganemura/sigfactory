# frozen_string_literal: true

# One booted shop a form (ONLY). A library outside the app writes a local through the Binding of a block,
# and Tally#total holds the block in a string that eval runs.
require "tmpdir"
LIBRARY = File.join(Dir.tmpdir, "frames_library", "frames.rb")
Dir.mkdir(File.dirname(LIBRARY)) unless Dir.exist?(File.dirname(LIBRARY))
File.write(LIBRARY, "module Frames\n  def self.run(&block) = block.binding.local_variable_set(:size, nil)\nend\n")
FORMS = {
  "right" => ["size.to_s", "1"], "block" => ["Frames.run { 1 }", "nil"],
  "eval" => ["eval(\"Frames.run { 1 }\")", "nil"], "instance_eval" => ["instance_eval(\"Frames.run { 1 }\")", "nil"], "kernel" => ["Kernel.eval(\"Frames.run { 1 }\")", "nil"]
}.freeze
form = ENV.fetch("ONLY")
code, value = FORMS.fetch(form)
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => { "app/models/tally.rb" => "class Tally\n  def total\n    size = 1\n    #{code}\n    size\n  end\nend\n", "config/initializers/frames.rb" => "require #{LIBRARY.inspect}\n" }
}.freeze
CASES = [[form, nil, value, "Tally#total"]].freeze
