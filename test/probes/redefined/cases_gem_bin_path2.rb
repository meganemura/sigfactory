# [name, source, run-time expression, target]: the type written for the target must hold the value.
# More ways the app gives Gem another bin_path before a load of Gem.bin_path with literal names.
S = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
W = "require \"tmpdir\"\nP = File.join(Dir.mktmpdir, \"z.rb\")\nFile.write(P, \"class ::B; def title = 1; end\")\n"
L = "load Gem.bin_path(\"rake\", \"rake\")\n"
CASES = [
  ["GB6 const_set of Gem", "#{S}#{W}module G2\n  def self.bin_path(*) = P\nend\nObject.send(:remove_const, :Gem)\nObject.const_set(:Gem, G2)\n#{L}", "B.new.label", "::A#label"],
  ["GB7 class << Gem", "#{S}#{W}class << Gem\n  def bin_path(*) = P\nend\n#{L}", "B.new.label", "::A#label"],
  ["GB9 Gem.instance_eval def", "#{S}#{W}Gem.instance_eval { def bin_path(*) = P }\n#{L}", "B.new.label", "::A#label"],
  ["GB10 singleton_class.send define_method", "#{S}#{W}Gem.singleton_class.send(:define_method, :bin_path) { |*| P }\n#{L}", "B.new.label", "::A#label"],
  ["GB11 define_singleton_method on a local holding Gem", "#{S}#{W}g = [Gem].first\ng.define_singleton_method(:bin_path) { |*| P }\n#{L}", "B.new.label", "::A#label"],
]
