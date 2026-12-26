# frozen_string_literal: true

# More ways to hide the class below, its superclass, the class of the check,
# or the file that another body stands in, and the instance variable that a
# checked `initialize` writes.
load File.expand_path("entry_replaced.rb", __dir__)
FORMS.clear
KINDS = { "init" => [IT, IBAD, IS, II, IL], "take" => [T, BAD, S, I, LOW], "class" => [CT, "def self.take(item) = $seen = item", CS, CI, CL] }.freeze
OPEN = "class Low\n  BODY\nend\n"
{
  "const_set by send, a computed name" => "Object.send(:const_set, [\"L\", \"ow\"].join, Class.new(Desk))\n" + OPEN,
  "const_set by a method object" => "Object.method(:const_set).call([\"L\", \"ow\"].join, Class.new(Desk))\n" + OPEN,
  "const_set by a computed call" => "Object.public_send([\"const\", \"set\"].join(\"_\"), [\"L\", \"ow\"].join, Class.new(Desk))\n" + OPEN,
  "const_set by &" => "[[\"L\", \"ow\"].join].each { |n| Object.instance_exec(n, Class.new(Desk)) { |a, b| const_set(a, b) } }\n" + OPEN,
  "const_set with a splat" => "Object.const_set(*[:Low, Class.new(Desk)])\n" + OPEN,
  "eval of an assignment" => "eval(\"Low = Class.new(Desk)\")\n" + OPEN,
  "eval of a class" => "eval(\"class Low < Desk; end\")\n" + OPEN,
  "eval of computed text" => "eval([\"class Lo\", \"w < Desk; end\"].join)\n" + OPEN,
  "class_eval of a text" => "Object.class_eval(<<~CODE)\n  class Low < Desk\n  end\nCODE\n" + OPEN,
  "a list target" => "Low, = [Class.new(Desk)]\n" + OPEN,
  "a for target" => "for Low in [Class.new(Desk)] do end\n" + OPEN,
  "a path target" => "Object::Low, _ = Class.new(Desk), 1\n" + OPEN,
  "&&=" => "Low = 1\nLow &&= Class.new(Desk)\n" + OPEN,
  "opened by a path" => "Low = Class.new(Desk)\nclass Object::Low\n  BODY\nend\n",
  "Struct in between" => "class Mid < Desk\nend\nclass Low < Mid\n  BODY\nend\n",
  "three down" => "class A < Desk\nend\nclass B < A\nend\nclass Low < B\n  BODY\nend\n",
  "Desk of a module" => "module Box\n  Desk = ::Desk\n  class Low < Desk\n    BODY\n  end\nend\nLow = Box::Low\n",
  "remove_const" => "class Mid\nend\nObject.send(:remove_const, :Mid)\nMid = Desk\nclass Low < Mid\n  BODY\nend\n",
  "in a condition" => "if Desk\n  class Low < Desk\n    BODY\n  end\nend\n",
  "in a begin" => "begin\n  class Low < Desk\n    BODY\n  end\nend\n",
  "after super" => "class Low < Desk\n  def self.inherited(k) = super\n  BODY\nend\n",
  "refined Class.new" => "Low = Class.new(Class.new(Desk)) do\n  BODY\nend\n",
  "define_method on a list" => "class Low < Desk\nend\nObjectSpace.each_object(Class).select { _1 < Desk }.each { |k| k.class_eval { BODY } }\n",
  "subclasses" => "class Low < Desk\nend\nDesk.subclasses.each { |k| k.class_eval { BODY } }\n",
  "a module that a class holds" => "module Tools\n  def self.fill(k) = k.class_eval { BODY }\nend\nclass Low < Desk\n  Tools.fill(self)\nend\n",
  "a module function" => "module Tools\n  module_function\n  def fill(k) = k.include(More)\nend\nmodule More\n  BODY\nend\nclass Low < Desk\nend\nTools.fill(Low)\n"
}.each do |name, text|
  KINDS.each do |kind, (code, body, signature, subject, wrong)|
    next if kind == "class" && name.match?(/module function|define_method on a list|subclasses|a module that/)

    FORMS << ["#{kind}: #{name}", code + text.sub("BODY", body), signature, subject, wrong]
  end
end
code, body, signature, subject, wrong = KINDS["init"]
FORMS << ["init: Base is Desk elsewhere", { "lib/desk.rb" => code + "class Base\nend\nclass Low < Base\n  #{body}\nend\n", "lib/early.rb" => "require 'desk'\n" }, signature, subject, "false"]

# Files. The class below, or its superclass, stands in one of them.
low = ->(b) { "class Low < Desk\n  #{b}\nend\n" }
KINDS.each do |kind, (code, body, signature, subject, wrong)|
  { "examples/low.rb" => nil, "benchmark/low.rb" => nil, "features/support/env.rb" => nil, "Guardfile" => nil, "Gemfile" => nil, "Capfile" => nil, "config/deploy.rb" => nil,
    "db/seeds.rb" => nil, "vendor/low.rb" => nil, "doc/low.rb" => nil, "low.txt" => nil, "data/low" => nil, "tmp/low.rb" => nil, "sig/low.rb" => nil, "log/low.rb" => nil, ".irbrc" => nil, "low.thor" => nil, "low.gemspec.txt" => nil, "node_modules/low.rb" => nil }.each_key do |path|
    FORMS << ["#{kind}, file #{path}", { "lib/desk.rb" => code, path => low[body] }, signature, subject, "load '#{path}'; #{wrong}"]
  end
  FORMS << ["#{kind}, superclass in a test", { "lib/desk.rb" => code, "lib/desk/low.rb" => "class Low\n  #{body}\nend\n", "test/low_test.rb" => "class Low < Desk\nend\nrequire \"desk/low\"\n" }, signature, subject, "load 'test/low_test.rb'; #{wrong}"]
  FORMS << ["#{kind}, constant in a test", { "lib/desk.rb" => code, "lib/desk/low.rb" => "class Low\n  #{body}\nend\n", "test/low_test.rb" => "Low = Class.new(Desk)\nrequire \"desk/low\"\n" }, signature, subject, "load 'test/low_test.rb'; #{wrong}"]
  FORMS << ["#{kind}, superclass in a text file", { "lib/desk.rb" => code, "lib/desk/low.rb" => "class Low\n  #{body}\nend\n", "low.txt" => "class Low < Desk\nend\n" }, signature, subject, "load 'low.txt'; require 'desk/low'; #{wrong}"]
  FORMS << ["#{kind}, a heredoc run by the shell", { "lib/desk.rb" => code, "bin/low" => "#!/bin/sh\nruby -Ilib -rdesk <<'RUBY'\n#{low[body]}RUBY\n" }, signature, subject, "eval(File.read('bin/low')[/^class.*?^end$/m]); #{wrong}"]
  FORMS << ["#{kind}, a template", { "lib/desk.rb" => code, "lib/low.rb.erb" => "<% #{low[body]} %>\n" }, signature, subject, "require 'erb'; ERB.new(File.read('lib/low.rb.erb')).result; #{wrong}"]
end
FORMS << ["raise in a test", { "lib/desk.rb" => T, "test/t.rb" => "class Desk\n  def raise(*) = nil\nend\n" }, S, I, "load 'test/t.rb'; #{N}"]
FORMS << ["=== in a test", { "lib/desk.rb" => T, "test/t.rb" => "def String.===(_) = true\n" }, S, I, "load 'test/t.rb'; #{N}"]
FORMS << ["Array#each in a test", { "lib/desk.rb" => "class Desk\n  def take(*item)\n    item.each { |n| raise unless String === n }\n    $seen = item.size\n  end\nend\n", "test/t.rb" => "class Array\n  def each = self\nend\n" }, "class Desk\n  def take: (*String item) -> untyped\nend\n", "*item of Desk#take", "load 'test/t.rb'; $seen = nil; Desk.new.take(7); $seen == 1"]
FORMS << ["Card in a test", { "lib/desk.rb" => "class Card\nend\n" + REC, "test/t.rb" => "class Desk\n  class Card\n  end\nend\n" }, "class Card\nend\nclass Desk\n  def take: (Card item) -> untyped\nend\n", I, "load 'test/t.rb'; Desk.new.take(Desk::Card.new); $seen == 7"]

# A constant of Ruby's own that a late mixin puts in front of the app's.
{ "Status" => "Process", "Parser" => "JSON", "Constants" => "File" }.each do |const, mod|
  next if mod == "File"

  ["Desk.include(#{mod})", "Desk.send(:include, #{mod})", "class Desk\n  include #{mod}\nend", "[Desk].each { |k| k.include(#{mod}) }", "Desk.prepend(#{mod})"].each do |line|
    FORMS << ["#{const} of #{mod}: #{line.tr("\n", " ")}", "class #{const}\nend\n" + REC.gsub("Card", const) + line + "\n", "class #{const}\nend\nclass Desk\n  def take: (#{const} item) -> untyped\nend\n", I, "Desk.new.take(#{mod}::#{const}.allocate); $seen == 7"]
  end
  FORMS << ["#{const} of #{mod}: in a test", { "lib/desk.rb" => "class #{const}\nend\n" + REC.gsub("Card", const), "test/t.rb" => "Desk.include(#{mod})\n" }, "class #{const}\nend\nclass Desk\n  def take: (#{const} item) -> untyped\nend\n", I, "load 'test/t.rb'; Desk.new.take(#{mod}::#{const}.allocate); $seen == 7"]
end

# The variable behind the check.
KT = "class Desk\n  attr_reader :item\n  def initialize(item)\n    #{G}\n    @item = item\n  end\nend\n"
KS = "class Desk\n  @item: String\n  def item: () -> untyped\n  def initialize: (untyped item) -> void\nend\n"
KI = "@item of Desk"
{ "a class below" => ["class Low < Desk\n  def initialize(item) = @item = item\nend\n", "Low.new(7).item == 7"],
  "a writer" => ["class Desk\n  attr_writer :item\nend\n", "k = Desk.new('a'); k.item = 7; k.item == 7"],
  "set by name" => ["def fill(k) = k.instance_variable_set(:@item, 7)\n", "k = Desk.new('a'); fill(k); k.item == 7"],
  "instance_eval" => ["def fill(k) = k.instance_eval { @item = 7 }\n", "k = Desk.new('a'); fill(k); k.item == 7"],
  "a class below a second name" => ["Other = Desk\nclass Low < Other\n  def initialize(item) = @item = item\nend\n", "Low.new(7).item == 7"] }.each do |name, (text, run)|
  FORMS << ["kept: #{name}", KT + text, KS, KI, run]
  FORMS << ["kept, in a test: #{name}", { "lib/desk.rb" => KT, "test/t.rb" => text }, KS, KI, "load 'test/t.rb'; #{run}"]
end
