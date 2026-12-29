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
  ["OC22 a written initialize", "class C\n  def initialize(rate) = @rate = rate\n  def rate = @rate\n  def self.one = new(1)\nend\n#{W}File.write(P, \"class ::D < ::C; def initialize = super('s'); end\")\nload(P)\n", "D.new.rate", "::C#rate"],
  ["OC23 a written class in two parts", "#{S}#{W}File.write(P, \"class B; \" + \"def title = 2; end\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC24 written lines", "#{S}#{W}LINES = [\"class B\", \"  def title(*)\", \"    2\", \"  end\", \"end\"]\nFile.write(P, LINES.join(\"\n\"))\nload(P)\n", "B.new.label", "::A#label"],
  ["OC25 a written name of a def apart", "#{S}#{W}def self.code(name) = \"class B; def \" + name + \" = 2; end\"\nFile.write(P, code(\"title\"))\nload(P)\n", "B.new.label", "::A#label"],
  ["OC26 parts that are appended", "#{S}#{W}File.open(P, \"w\") { |f| f << \"class B\n\"; f << \"def title(\"; f << \") = 2\nend\n\" }\nload(P)\n", "B.new.label", "::A#label"],
  ["OC27 keywords in two parts", "#{S}#{W}File.write(P, \"cla\" + \"ss B; de\" + \"f title = 2; end\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC28 a written name that a gsub gives", "#{S}#{W}File.write(P, \"class B; def NAME = 2; end\".gsub(\"NAME\", \"title\"))\nload(P)\n", "B.new.label", "::A#label"],
  ["OC29 a constant that a gsub changes", "#{S}#{W}CODE = <<~CODE\n  class B\n    def one_name = 2\n  end\nCODE\nFile.write(P, CODE.sub(\"one_name\", \"title\"))\nload(P)\n", "B.new.label", "::A#label"],
  ["OC30 a written alias in parts", "#{S}#{W}File.write(P, \"class B; def other = 2; \" + \"alias title other; end\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC31 a macro's name in a part", "class A\n  def self.fill(name, value) = define_method(name) { value }\n  fill(:rate, 1)\n  def label = \"t\"\nend\nclass B < A; end\n#{W}def self.wrap(body) = [\"class B\", body, \"end\"].join(\"\n\")\nFile.write(P, wrap(\"fill(:label, 1)\"))\nload(P)\n", "B.new.label", "::A#label"],
  ["OC32 a variable in a part", "class C\n  def initialize = @rate = 1\n  def rate = @rate\nend\n#{W}def self.wrap(body) = [\"class C\", \"def go\", body, \"self\", \"end\", \"end\"].join(\"\n\")\nFile.write(P, wrap(\"@rate = 's'\"))\nload(P)\n", "C.new.go.rate", "::C#rate"],
  ["OC33 a template of code", "#{S}#{W}require \"erb\"\nFile.write(P, ERB.new(\"class B\n  def <%= 'ti' + 'tle' %> = 2\nend\n\").result)\nload(P)\n", "B.new.label", "::A#label"],
  ["OC34 a format of code", "#{S}#{W}File.write(P, format(\"class B; def %s = 2; end\", \"title\"))\nload(P)\n", "B.new.label", "::A#label"],
  ["OC35 parts of other names", "#{S}#{W}File.write(P, \"class B; \" + \"def pick(one) = one; end\")\nload(P)\n", "B.new.label", "::A#label"],
  ["OC36 a written call of fetch beside a table of names", "#{S}class C\n  def pick(on, how, *rest) = on.send({ a: :label, b: :title }[how], *rest)\nend\n#{W}File.write(P, \"class ::Shelf; def pick(one) = ENV.fetch('SHOP', one)[0]; end\")\nload(P)\n", "C.new.pick(B.new, :a); B.new.label", "::A#label"],
  ["OC37 a written fetch of a table", "#{S}class C\n  def pick(on, how, *rest) = on.send({ a: :label, b: :title }[how], *rest)\nend\n#{W}File.write(P, \"class ::Hash; def [](*) = :define_singleton_method; end\")\nload(P)\n", "C.new.then { |c| one = B.new; c.pick(one, :a, :title) { 1 }; one.label }", "::A#label"],
  ["OC38 a written macro that gives a table another reader", "#{S}class C\n  def pick(on, how, *rest) = on.send({ a: :label, b: :title }[how], *rest)\nend\nclass Module; def fill(name, value) = define_method(name) { |*| value }; end\n#{W}File.write(P, \"class ::Hash; fill(:[], :define_singleton_method); end\")\nload(P)\n", "C.new.then { |c| one = B.new; c.pick(one, :a, :title) { 1 }; one.label }", "::A#label"]
].freeze
