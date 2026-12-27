# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A load of a path that no text settles runs code from outside the project,
# which is taken to change no type (ClosedWorld::OUTSIDE), so no case here
# lets a file from outside open a class. What the project itself may load
# gets no such premise: each case after the first three does so.
S = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
W = "require \"tmpdir\"\nP = File.join(Dir.mktmpdir, \"z.rb\")\n"
CASES = [
  ["OC1 a settings file of the user", "#{S}def settings(path) = File.exist?(path) && load(path)\nsettings(ENV.fetch(\"SHOP_SETTINGS\", \"none\"))\n", "B.new.label", "::A#label"],
  ["OC2 a written file of settings", "#{S}#{W}File.write(P, \"$rate = 2\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC3 a sentence with the words of a definition", "#{S}#{W}puts \"every class that you include\"\nFile.write(P, \"\")\nload P\n", "B.new.label", "::A#label"],
  ["OC4 a written class", "#{S}#{W}File.write(P, \"class ::B; def title = 1; end\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC5 a written class with a computed name", "#{S}#{W}n = B.name\nFile.write(P, \"class ::\#{n}; def title = 1; end\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC6 a written definer", "#{S}#{W}File.write(P, \"B.define_method(:title) { 1 }\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC7 a written send of a definer", "#{S}#{W}File.write(P, \"B.send(:define_method, :title) { 1 }\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC8 a written heredoc", "#{S}#{W}File.open(P, \"w\") { |f| f << <<~CODE }\n  class ::B\n    def title = 1\n  end\nCODE\nload(P)\n", "B.new.label", "::A#label"],
  ["OC9 a written include at the top", "#{S}#{W}module N\n  def title = 1\nend\nclass D\n  def plain = title\n  def self.x = 1\nend\nFile.write(P, \"B.prepend(N)\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC10 a written constant that holds the class", "#{S}#{W}CODE = \"class ::B; def title = 1; end\"\nFile.binwrite(P, CODE)\nload(P)\n", "B.new.label", "::A#label"],
  ["OC11 a written variable", "class C\n  def initialize = @rate = 1\n  def rate = @rate\nend\n#{W}ONE = C.new\nFile.write(P, \"ONE.instance_variable_set(:@rate, 's')\")\nload(P)\n", "ONE.rate", "::C#rate"],
  ["OC12 a load into a module", "#{S}#{W}File.write(P, \"B.define_method(:title) { 1 }\")\nload(P, true)\n", "B.new.label", "::A#label"],
  ["OC13 a send of load", "#{S}#{W}File.write(P, \"class ::B; def title = 1; end\")\nKernel.send(:load, P)\n", "B.new.label", "::A#label"],
  ["OC14 a text beside the code", { "a.rb" => "#{S}def self.read(name) = load(File.join(__dir__, name + \".rb\"))\nread([\"late\"].first)\n", "late.rb" => "class B\n  def title = 1\nend\n" }, "B.new.label", "::A#label"],
  ["OC15 a file of the project in another folder", { "a.rb" => "#{S}def self.read(name) = load(File.join(__dir__, \"..\", name))\nread([\"extras/late.rb\"].first)\n", "../extras/late.rb" => "class B\n  def title = 1\nend\n" }, "B.new.label", "::A#label"],
  ["OC16 a file of the project with no ending", { "a.rb" => "#{S}def self.read(name) = load(File.join(__dir__, \"..\", *name))\nread([\"extras\", \"late\"])\n", "../extras/late" => "class B\n  def title = 1\nend\n" }, "B.new.label", "::A#label"],
  ["OC17 a settings file beside a table of names", "#{S}class C\n  def pick(on, how) = on.send({ a: :label, b: :title }[how])\nend\ndef settings(path) = File.exist?(path) && load(path)\nsettings(ENV.fetch(\"SHOP_SETTINGS\", \"none\"))\n", "C.new.pick(B.new, :a)", "::A#label"],
  ["OC18 a written class of other names", "#{S}#{W}File.write(P, \"class ::B; def pick(one) = one; end\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC19 a written macro that is handed a name", "class A\n  def self.fill(name, value) = define_method(name) { value }\n  fill(:rate, 1)\n  def label = \"t\"\nend\nclass B < A; end\n#{W}File.write(P, \"class ::B; fill(:label, 1); end\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC20 a written call of a private method", "class A\n  def self.go = new.send(:keep, 1)\n  def kept = @kept\n  private\n  def keep(value) = @kept = value\nend\nclass B < A; end\nA.go\n#{W}File.write(P, \"class ::B; def run = tap { keep('s') }; end\")\nload(P)\n", "B.new.run.kept", "::A#kept"],
  ["OC21 a written new", "class C\n  def initialize(rate) = @rate = rate\n  def rate = @rate\n  def self.one = new(1)\nend\n#{W}File.write(P, \"class ::D; def self.run = ::C.new('s'); end\")\nload(P)\n", "D.run.rate", "::C#rate"],
  ["OC22 a written initialize", "class C\n  def initialize(rate) = @rate = rate\n  def rate = @rate\n  def self.one = new(1)\nend\n#{W}File.write(P, \"class ::D < ::C; def initialize = super('s'); end\")\nload(P)\n", "D.new.rate", "::C#rate"]
].freeze
