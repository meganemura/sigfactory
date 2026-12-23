# frozen_string_literal: true

# Which class bodies bring a method of a hidden name to other class bodies,
# where it may answer `private`: Ruby against ClosedWorld.directive. A line
# with directive=nil and a class or method after ruby= is a wrong answer.
#
#   SIGFACTORY=<checkout> bundle exec ruby directive_owners.rb
$LOAD_PATH.unshift File.join(ENV.fetch("SIGFACTORY"), "lib")
require "sigfactory"
N = "NAMES = [%w[pri vate].join].freeze\n"; B = "\n  attr_accessor(*NAMES)\nend\n"
{ "a plain" => "class Kit#{B}", "b singleton" => "class Kit\n  class << self#{B}end\n", "c Module" => "class Kit < Module#{B}", "d const superclass" => "Kind = Module\nclass Kit < Kind#{B}", "e Class.new" => "Kit = Class.new(Module)\nclass Kit#{B}",
 "f inline Class.new" => "class Kit < Class.new(Module)#{B}", "g Object" => "class Object#{B}", "g2 ::Object" => "class ::Object#{B}", "g3 in a module" => "module Out\nclass ::Object#{B}end\n", "h alias of Object" => "Top = Object\nclass Top#{B}", "i alias of Module" => "Kit = Module\nclass Kit#{B}", "i2 alias of Class" => "Kit = Class\nclass Kit#{B}",
 "j method superclass" => "def pick = Module\nclass Kit < pick#{B}", "k const_set" => "Object.const_set(:Kit, Class.new(Module))\nclass Kit#{B}", "l const_get" => "Kit = Object.const_get(:Module)\nclass Kit#{B}", "l2 multiple" => "Kit, REST = Object, 1\nclass Kit#{B}", "l3 ||=" => "Kit ||= Object\nclass Kit#{B}", "l4 list" => "Kit = [Object].first\nclass Kit#{B}",
 "o nested alias" => "module Out\n  Kit = ::Object\nend\nclass Out::Kit#{B}", "o2 nested alias, body" => "module Out\n  Kit = ::Object\n  class Kit#{B}end\n", "p module" => "module Kit#{B}", "q two levels" => "class Mid < Module\nend\nclass Kit < Mid#{B}", "r two levels, a constant" => "class Mid < Module\nend\nTop = Mid\nclass Kit < Top#{B}",
 "s superclass elsewhere" => "class Kit < Module\nend\nclass Kit#{B}", "t singleton_class" => "class Kit\n  singleton_class.attr_accessor(*NAMES)\nend\n", "u condition" => "class Kit < (ENV['NONE'] ? Object : Module)#{B}", "v a gem's" => "class Kit < Gem::Kind#{B}" }.each do |name, text|
  said = Sigfactory::ClosedWorld.directive({ "a.rb" => N + text })
  r, w = IO.pipe
  pid = fork { $stderr.reopen(File::NULL); $stdout.reopen(File::NULL); seen = false
    begin
      eval("module Gem; class Kind < Module; end; end\n" + N + text, TOPLEVEL_BINDING)
      kit = [Module, Class, *ObjectSpace.each_object(Class).select { _1 <= Module && !_1.singleton_class? }].find { |k| k.instance_method(:private).owner != Module rescue false } || (Object.const_get(:Kit).method(:private).owner != Module rescue false)
      kit ||= Object.new.method(:private) rescue kit
      w.write kit.inspect
    rescue Exception; w.write "ERR #{$!.message[0, 60]}"; end; w.close; exit!(0) }
  w.close; real = r.read; Process.wait(pid)
  puts "#{name.ljust(28)} directive=#{said.inspect} ruby=#{real}"
end
