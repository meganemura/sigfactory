# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A load of Gem.bin_path with literal names runs whatever file Gem.bin_path answers with.
S = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
W = "require \"tmpdir\"\nP = File.join(Dir.mktmpdir, \"z.rb\")\nFile.write(P, \"class ::B; def title = 1; end\")\n"
CASES = [
  ["GB0 control computed load", "#{S}#{W}load(P)\n", "B.new.label", "::A#label"],
  ["GB1 Gem.bin_path redefined by def Gem.", "#{S}#{W}def Gem.bin_path(*) = P\nload Gem.bin_path(\"rake\", \"rake\")\n", "B.new.label", "::A#label"],
  ["GB2 Gem.bin_path redefined in module Gem", "#{S}#{W}module Gem\n  def self.bin_path(*) = P\nend\nload Gem.bin_path(\"rake\", \"rake\")\n", "B.new.label", "::A#label"],
  ["GB3 Gem.singleton_class.prepend", "#{S}#{W}Gem.singleton_class.prepend(Module.new { def bin_path(*) = P })\nload ::Gem.bin_path(\"rake\", \"rake\")\n", "B.new.label", "::A#label"],
  ["GB4 Gem constant replaced", "#{S}#{W}module G2\n  def self.bin_path(*) = P\nend\nObject.send(:remove_const, :Gem)\nGem = G2\nload Gem.bin_path(\"rake\", \"rake\")\n", "B.new.label", "::A#label"],
  ["GB5 Gem.define_singleton_method", "#{S}#{W}Gem.define_singleton_method(:bin_path) { |*| P }\nload Gem.bin_path(\"rake\", \"rake\")\n", "B.new.label", "::A#label"],
]
