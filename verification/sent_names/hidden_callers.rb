# frozen_string_literal: true

# Ways for a name to reach the parameter of a private method that calls by
# it, `Rows.public_send(side, name)`, past the calls that spell the method.
# Ruby runs each text and notes the names that Rows was sent. GivenNames
# reads the same text and says which names the parameter can hold. A name
# that Ruby saw and GivenNames leaves out is a wrong answer.
#
#   SIGFACTORY=<checkout> bundle exec ruby hidden_callers.rb [PATTERN]
$LOAD_PATH.unshift File.join(ENV.fetch("SIGFACTORY"), "lib")
require "sigfactory"
require "active_support/all"

# What no text spells: the method's name, and the words that show it.
HIDDEN = 'NAME = %w[ref used].join, LAST = [%w[pub lic].join, %w[met hod].join, %w[se nd].join].freeze'
ROWS = "class Rows\n  SEEN = []\n  def self.method_missing(name, *) = SEEN << name.to_s\n  def self.respond_to_missing?(*) = true\nend\n"
SHAPES = {
  "first" => ["class Shelf\n  def go\n    refused(:first, 1)\n    refused(:last, 2)\n  end\n\n  private\n\n  def refused(side, name)\n    Rows.public_send(side, name)\n  end\nend\n", ["%w[ev il].join.to_sym", "3"], "Shelf#refused"],
  "second" => ["class Shelf\n  def go\n    refused(1, :first)\n    refused(2, :last)\n  end\n\n  private\n\n  def refused(name, side)\n    Rows.public_send(side, name)\n  end\nend\n", ["3", "%w[ev il].join.to_sym"], "Shelf#refused"]
}.freeze

# ARGS stands for the two arguments, and EVIL for them as one list.
WAYS = {
  "control" => "Shelf.new.go",
  "send of send of send" => "Shelf.new.send(:send, :send, NAME, ARGS)",
  "interpolated send of send of send" => "part = 'used'; Shelf.new.send(:send, :public_send, :send, \"ref\#{part}\", ARGS)",
  "interpolated send of method of send" => "part = 'used'; Shelf.new.send(:method, :send).call(\"ref\#{part}\", ARGS)",
  "interpolated send of a constant" => "SENDS = :send; part = 'used'; Shelf.new.public_send(SENDS, \"ref\#{part}\", ARGS)",
  "interpolated send of a local" => "way = :send; part = 'used'; Shelf.new.public_send(way, \"ref\#{part}\", ARGS)",
  "interpolated send of a condition" => "part = 'used'; Shelf.new.public_send(part ? :send : :itself, \"ref\#{part}\", ARGS)",
  "interpolated name in a list with send" => "part = 'used'; Shelf.new.public_send(*[:send, \"ref\#{part}\", ARGS])",
  "interpolated name in a list of calls" => "part = 'used'; [[:send, \"ref\#{part}\", ARGS]].each { |all| Shelf.new.public_send(*all) }",
  "interpolated name to an alias of send" => "class Shelf; alias_method :go_on, :send; end; part = 'used'; Shelf.new.go_on(\"ref\#{part}\", ARGS)",
  "interpolated name to an alias by the word" => "class Shelf; alias go_on send; end; part = 'used'; Shelf.new.go_on(\"ref\#{part}\", ARGS)",
  "interpolated name to a delegated send" => "require 'forwardable'; class Way; extend Forwardable; def_delegator :to, :send, :go_on; def to = Shelf.new; end; part = 'used'; Way.new.go_on(\"ref\#{part}\", ARGS)",
  "interpolated name to a method of its own" => "class Way; def hand(one, *all) = one.send(*all); end; part = 'used'; Way.new.hand(Shelf.new, \"ref\#{part}\", ARGS)",
  "interpolated name through a block" => "part = 'used'; [\"ref\#{part}\"].each { |name| Shelf.new.send(name, ARGS) }",
  "interpolated name, curried" => "part = 'used'; Shelf.new.method(:send).curry(3)[\"ref\#{part}\"][*[ARGS].flatten]",
  "interpolated name, a proc of send" => "part = 'used'; Shelf.new.method(:send).to_proc.(\"ref\#{part}\", ARGS)",
  "interpolated name, tap" => "part = 'used'; Shelf.new.tap { |one| one.__send__(:send, \"ref\#{part}\", ARGS) }",
  "interpolated name, instance_exec" => "part = 'used'; Shelf.new.instance_exec(\"ref\#{part}\") { |name| send(name, ARGS) }",
  "a name by format, public" => "Shelf.send(:public, format('ref%s', 'used'))\nShelf.new.refused(ARGS)",
  "a name by format, instance_method" => "Shelf.instance_method(format('ref%s', 'used')).bind_call(Shelf.new, ARGS)",
  "a name by sub" => "Shelf.new.send('refuse_'.sub('_', 'd'), ARGS)",
  "a name by succ" => "Shelf.new.send('refusec'.succ, ARGS)",
  "a name by a slice" => "Shelf.new.send(:send, 'refusedly'[0, 7], ARGS)",
  "a name by <<" => "name = +'ref'; name << 'used'; Shelf.new.send(:send, name, ARGS)",
  "a name by concat in place" => "Shelf.new.send(:send, 'ref'.dup.concat('used'), ARGS)",
  "a name from a heredoc" => "Shelf.new.send(:send, <<~N.strip, ARGS)\n  refu\#{'sed'}\nN",
  "a name from a list of its class" => "Shelf.new.send(:send, Shelf.private_instance_methods(false).first, ARGS)",
  "a name by completion" => "Shelf.new.send(:send, Shelf.private_instance_methods(false).find { _1.end_with?('ed') }, ARGS)",
  "private_method_defined and public" => "Shelf.class_exec { public(*private_instance_methods(false)) }\nShelf.new.refused(ARGS)",
  "public with an interpolated word" => "part = 'used'; class Shelf; end; Shelf.class_exec(part) { |p| public :\"ref\#{p}\" }\nShelf.new.refused(ARGS)",
  "a subclass opens it" => "class Low < Shelf; public :\"ref\#{'used'}\"; end\nLow.new.refused(ARGS)",
  "a subclass's own def" => "class Low < Shelf; def go_on(*all) = refused(*all); end\nLow.new.go_on(ARGS)",
  "a subclass's own super" => "class Low < Shelf; def refused(*all) = super; end\nLow.new.refused(ARGS)",
  "a mixed-in super" => "module Lay; def refused(*all) = super; end\nShelf.prepend(Lay)\nShelf.new.refused(ARGS)",
  "a default of a caller" => "class Shelf; def go_on(all = [ARGS]) = refused(*all); end\nShelf.new.go_on",
  "a caller with a splat" => "class Shelf; def go_on(*all) = refused(*all); end\nShelf.new.go_on(ARGS)",
  "a caller that forwards" => "class Shelf; def go_on(...) = refused(...); end\nShelf.new.go_on(ARGS)",
  "a caller with anonymous rest" => "class Shelf; def go_on(*) = refused(*); end\nShelf.new.go_on(ARGS)",
  "send" => "Shelf.new.send(NAME, ARGS)",
  "send of send" => "Shelf.new.send(:send, NAME, ARGS)",
  "send of a text send" => "Shelf.new.send('send', NAME, ARGS)",
  "send of __send__" => "Shelf.new.send(:__send__, NAME, ARGS)",
  "public_send of send" => "Shelf.new.public_send(:send, NAME, ARGS)",
  "public_send of __send__" => "Shelf.new.public_send(:__send__, NAME, ARGS)",
  "public_send of a computed send" => "Shelf.new.public_send(WORDS[2], NAME, ARGS)",
  "__send__ of send" => "Shelf.new.__send__(:send, NAME, ARGS)",
  "try of send" => "Shelf.new.try(:send, NAME, ARGS)",
  "try! of send" => "Shelf.new.try!(:send, NAME, ARGS)",
  "method of send" => "Shelf.new.method(:send).call(NAME, ARGS)",
  "method of send, unbound" => "Kernel.instance_method(:send).bind_call(Shelf.new, NAME, ARGS)",
  "method of __send__" => "BasicObject.instance_method(:__send__).bind_call(Shelf.new, NAME, ARGS)",
  "public_method of send" => "Shelf.new.public_method(:send).call(NAME, ARGS)",
  "send of method" => "Shelf.new.send(:method, NAME).call(ARGS)",
  "send of instance_method" => "Shelf.send(:instance_method, NAME).bind_call(Shelf.new, ARGS)",
  "send of a computed method" => "Shelf.new.send(WORDS[1], NAME).call(ARGS)",
  "public_send of method" => "Shelf.new.public_send(:method, NAME).call(ARGS)",
  "public_send of a computed method" => "Shelf.new.public_send(WORDS[1], NAME).call(ARGS)",
  "try of method" => "Shelf.new.try(:method, NAME).call(ARGS)",
  "method of method" => "Shelf.new.method(:method).call(NAME).call(ARGS)",
  "send's to_proc" => ":send.to_proc.call(Shelf.new, NAME, ARGS)",
  "&:send" => "def self.hand(*all) = yield(*all)\nhand(Shelf.new, NAME, ARGS, &:send)",
  "& of a computed send" => "def self.hand(*all) = yield(*all)\nhand(Shelf.new, NAME, ARGS, &WORDS[2].to_sym)",
  "&method(:send)" => "def self.hand(*all) = yield(*all)\nhand(NAME, ARGS, &Shelf.new.method(:send))",
  "&:method" => "def self.hand(*all) = yield(*all)\nhand(Shelf.new, NAME, &:method).call(ARGS)",
  "map(&method(:method))" => "[NAME].map(&Shelf.new.method(:method)).first.call(ARGS)",
  "enum_for" => "Shelf.new.enum_for(NAME, ARGS).each { }",
  "send of enum_for" => "Shelf.new.send(:enum_for, NAME, ARGS).each { }",
  "Enumerator.new of a kind" => "Shelf.new.to_enum(NAME, ARGS).size; Shelf.new.to_enum(NAME, ARGS).to_a",
  "a fold" => "[3].inject(Shelf.new, NAME) rescue 0; Shelf.new.send(NAME, ARGS)",
  "public" => "class Shelf; public(NAME); end\nShelf.new.public_send(NAME, ARGS)",
  "public by send" => "Shelf.send(:public, NAME)\nShelf.new.public_send(NAME, ARGS)",
  "public by a computed send" => "Shelf.send(WORDS[0], NAME)\nShelf.new.public_send(NAME, ARGS)",
  "public by public_send of send" => "Shelf.public_send(:send, :public, NAME)\nShelf.new.public_send(NAME, ARGS)",
  "public by send of send" => "Shelf.send(:send, :public, NAME)\nShelf.new.public_send(NAME, ARGS)",
  "public by method" => "Shelf.method(:public).call(NAME)\nShelf.new.public_send(NAME, ARGS)",
  "public by &method" => "class Shelf; [NAME].each(&method(:public)); end\nShelf.new.public_send(NAME, ARGS)",
  "public by &:" => "def self.hand(*all) = yield(*all)\nhand(Shelf, NAME, &:public)\nShelf.new.public_send(NAME, ARGS)",
  "public by instance_exec" => "Shelf.instance_exec(NAME, &:public) rescue 0\nShelf.new.public_send(NAME, ARGS)",
  "public by try" => "Shelf.try(:public, NAME)\nShelf.new.public_send(NAME, ARGS)",
  "public by an unbound method" => "Module.instance_method(:public).bind_call(Shelf, NAME)\nShelf.new.public_send(NAME, ARGS)",
  "public over all" => "class Shelf; private_instance_methods(false).each { |name| public name }; end\nShelf.new.public_send(NAME, ARGS)",
  "public with a list" => "class Shelf; public private_instance_methods(false); end\nShelf.new.public_send(NAME, ARGS)",
  "public below" => "class Tall < Shelf; public(*private_instance_methods.grep(/used/)); end\nTall.new.public_send(NAME, ARGS)",
  "module_function" => "module Kit; module_function(*instance_methods); end\nShelf.new.send(NAME, ARGS)",
  "alias_method" => "class Shelf; alias_method :shown, NAME; end\nShelf.new.send(:shown, ARGS)",
  "alias_method by send" => "Shelf.send(:alias_method, :shown, NAME)\nShelf.new.send(:shown, ARGS)",
  "alias_method by send, two" => "Shelf.send(WORDS[2], :alias_method, :shown, NAME)\nShelf.new.send(:shown, ARGS)",
  "alias_method by method" => "Shelf.method(:alias_method).call(:shown, NAME)\nShelf.new.send(:shown, ARGS)",
  "define_method of a method" => "class Shelf; define_method(:shown, instance_method(NAME)); end\nShelf.new.shown(ARGS)",
  "instance_method over all" => "Shelf.private_instance_methods(false).map { Shelf.instance_method(_1) }.last.bind_call(Shelf.new, ARGS)",
  "methods by grep" => "shelf = Shelf.new; shelf.private_methods(false).grep(/used/).each { shelf.send(_1, ARGS) }",
  "super of a computed def" => "class Tall < Shelf; define_method(NAME) { |a, b| super(a, b) }; end\nTall.new.public_send(NAME, ARGS)",
  "zsuper in a prepended def" => "module Front; define_method(NAME) { |*all| super(*all) }; end\nShelf.prepend(Front)\nShelf.new.public_send(NAME, ARGS)",
  "super_method" => "class Tall < Shelf; define_method(NAME) { |a, b| nil }; end\nTall.new.method(NAME).super_method.call(ARGS)",
  "delegate" => "class Desk; def shelf = Shelf.new; delegate NAME, to: :shelf; end\n(Desk.new.public_send(NAME, ARGS) rescue 0)",
  "delegate, private" => "class Shelf; def itself_too = self; delegate(*[NAME], to: :itself_too, prefix: :a); end\n(Shelf.new.public_send(%w[a_ref used].join, ARGS) rescue 0)",
  "def_delegator" => "require 'forwardable'\nclass Desk; extend Forwardable; def shelf = Shelf.new; def_delegator :shelf, NAME, :shown; end\nDesk.new.shown(ARGS)",
  "def_delegators" => "require 'forwardable'\nclass Desk; extend Forwardable; def shelf = Shelf.new; def_delegators(:shelf, *[NAME]); end\nDesk.new.public_send(NAME, ARGS)",
  "instance_delegate" => "require 'forwardable'\nclass Desk; extend Forwardable; def shelf = Shelf.new; instance_delegate(%i[size] + [NAME.to_sym] => :shelf); end\nDesk.new.public_send(NAME, ARGS)",
  "SimpleDelegator" => "require 'delegate'\nSimpleDelegator.new(Shelf.new).public_send(:send, NAME, ARGS) rescue 0",
  "delegate_missing" => "class Desk; def initialize = @shelf = Shelf.new; delegate_missing_to :@shelf; end\n(Desk.new.public_send(NAME, ARGS) rescue 0)",
  "rescue_from" => "require 'active_support/rescuable'\nclass Shelf; include ActiveSupport::Rescuable; rescue_from(StandardError, with: NAME.to_sym); end\nShelf.new.rescue_with_handler(StandardError.new) rescue 0",
  "callbacks" => "class Shelf; include ActiveSupport::Callbacks; define_callbacks :save; set_callback(:save, :before, NAME.to_sym); end\nShelf.new.run_callbacks(:save) rescue 0",
  "instance_eval of text" => "Shelf.new.instance_eval(NAME + '(:evil, :evil)')",
  "a proc of a name" => "NAME.to_sym.to_proc.call(Shelf.new, ARGS) rescue 0",
  "a proc of a name on self" => "class Shelf; def all(*list) = [NAME.to_sym.to_proc.call(self, *list)]; end\nShelf.new.all(ARGS) rescue 0",
  "instance_exec of a name" => "Shelf.new.instance_exec(Shelf.new, ARGS, &NAME.to_sym) rescue 0",
  "a refinement" => "module Fine; refine(Shelf) { public(*[NAME]) }; end rescue 0\nShelf.new.send(NAME, ARGS)",
  "interpolated method" => "part = 'used'; Shelf.new.method(\"ref\#{part}\").call(ARGS)",
  "interpolated send of send" => "part = 'used'; Shelf.new.send(:send, \"ref\#{part}\", ARGS)",
  "interpolated public_send of send" => "part = 'used'; Shelf.new.public_send(:send, \"ref\#{part}\", ARGS)",
  "interpolated send of method" => "part = 'used'; Shelf.new.send(:method, \"ref\#{part}\").call(ARGS)",
  "interpolated public" => "part = 'used'; class Shelf; public \"ref\#{%w[used].first}\"; end\nShelf.new.public_send(NAME, ARGS)",
  "interpolated try of send" => "part = 'used'; Shelf.new.try(:send, :\"ref\#{part}\", ARGS)",
  "interpolated enum_for" => "part = 'used'; Shelf.new.enum_for(:\"ref\#{part}\", ARGS).to_a",
  "interpolated method of send" => "part = 'used'; Shelf.new.method(:send).call(\"ref\#{part}\", ARGS)",
  "a local of an interpolation" => "part = 'used'; name = \"ref\#{part}\"; Shelf.new.public_send(:send, name, ARGS)",
  "joined strings" => "Shelf.new.public_send(:send, 'ref' 'used', ARGS)",
  "joined strings, escaped" => "Shelf.new.public_send(:send, \"r\\x65fused\", ARGS)",
  "added strings" => "Shelf.new.public_send(:send, 'ref' + 'used', ARGS)",
  "a percent format" => "Shelf.new.public_send(:send, 'ref%s' % 'used', ARGS)",
  "another class's method of the name" => "class Tall < Shelf; class_eval { define_method(NAME) { |a, b| super(a, b) } }; end\nTall.new.public_send(NAME, ARGS)"
}.freeze

# Ways to write the def so that a `private` before it does not hide it, and
# a public call by a computed name.
LEVELS = {
  "send(:public)" => "  send(:public)\n", "__send__(:public)" => "  __send__(:public)\n", "public_send(:public)" => "  public_send(:public)\n",
  "send of a text" => "  send('public')\n", "self.public" => "  self.public\n", "public()" => "  public()\n", "public *[]" => "  public(*[])\n",
  "method(:public).call" => "  method(:public).call\n", "class_eval of text" => "  class_eval('public')\n", "eval of text" => "  eval('public')\n",
  "class_eval block" => "  class_eval { public }\n", "instance_exec(&:public)" => "  instance_exec(&:public)\n", "tap(&:public)" => "  tap(&:public)\n", "then(&:public)" => "  then(&:public)\n",
  "a computed send" => "  send(WORDS[0])\n", "a send in a block" => "  %w[public].each { send(_1) }\n", "protected by send" => "  send(:protected)\n", "module_function by send" => "  send(:module_function) rescue 0\n",
  "try" => "  try(:public)\n", "public_send(:send)" => "  public_send(:send, :public)\n", "a macro" => "  Opener.open(self)\n", "an included hook" => "  include Opened\n", "concerning" => "  concerning(:Lids) { }\n"
}.freeze
OPENER = "module Opener; def self.open(klass) = klass.send(:public); end\nmodule Opened; def self.included(base) = base.send(:public); end\n"
WORDS = "NAME = %w[ref used].join\nWORDS = [%w[pub lic].join, %w[met hod].join, %w[se nd].join].freeze\n"

def judge(shape, body, target, more)
  text = "#{body}\n"
  reader, writer = IO.pipe
  pid = fork do
    reader.close
    $stderr.reopen(File::NULL)
    error = nil
    begin
      TOPLEVEL_BINDING.eval(ROWS + WORDS + text + more)
    rescue Exception => e # rubocop:disable Lint/RescueException
      error = "#{e.class}: #{e.message.lines.first.to_s.strip[0, 60]}"
    end
    writer.write(Marshal.dump([(Object.const_get(:Rows)::SEEN rescue []), error]))
    writer.close
    exit!(0)
  end
  writer.close
  seen, error = Marshal.load(reader.read)
  Process.wait(pid)
  texts = { "rows.rb" => ROWS, "words.rb" => WORDS, "shelf.rb" => text, "more.rb" => more }
  held = Sigfactory::GivenNames.new(texts.values.map { Prism.parse(_1).value }, [], [], { target => [] }).sent(texts)
  names = held["shelf.rb"]&.last&.values&.flatten
  evil = seen.include?("evil")
  verdict = if !evil then "no way" elsif names.nil? then "seen" else "MISS" end
  verdict = names ? "control ok" : "CONTROL LOST" if shape == "control"
  [verdict, seen.uniq, names, error]
end

pattern = Regexp.new(ARGV[0] || "")
counts = Hash.new(0)
SHAPES.each do |name, (body, arguments, target)|
  WAYS.each do |way, code|
    next unless way.match?(pattern)

    verdict, seen, names, error = judge(way, body, target, code.gsub("ARGS", arguments.join(", ")) + "\n")
    counts[verdict] += 1
    puts "#{verdict.ljust(8)} #{name.ljust(6)} #{way}#{" -> #{names.inspect}" if verdict == "MISS"}#{"  (#{seen.inspect} #{error})" if verdict == "no way"}" unless verdict == "seen" && !ENV["ALL"]
  end
  LEVELS.each do |way, line|
    next unless way.match?(pattern)

    opened = body.sub("  private\n", "  private\n\n#{line}")
    verdict, seen, names, error = judge(way, OPENER + opened, target, "Shelf.new.public_send(NAME, #{arguments.join(", ")})\n")
    counts[verdict] += 1
    puts "#{verdict.ljust(8)} #{name.ljust(6)} level: #{way}#{"  (#{seen.inspect} #{error})" if verdict == "no way"}" unless verdict == "seen" && !ENV["ALL"]
  end
end
puts counts.inspect
