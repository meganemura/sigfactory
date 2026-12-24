# frozen_string_literal: true

# Texts that reach the class ERB by a string, where `view.result` may then run any code, for
# Redefined.places, which must count Box#x. Run with `ruby -I<checkout>/lib template_names.rb`.
require "sigfactory"
TEXTS = {
  "right, no name" => "view.result",
  "a class by its name" => "Object.const_get(\"ERB\").new(code)\nview.result",
  "a list in one string" => "\"ERB,Haml\".split(\",\").map { Object.const_get(_1).new(code) }\nview.result",
  "words in one string" => "\"ERB Haml\".split.map { Object.const_get(_1).new(code) }\nview.result",
  "a name in a pair" => "Object.const_get(\"erb=ERB\"[4..]).new(code)\nview.result",
  "a name with a dot" => "Object.const_get(\"ERB.new\".delete_suffix(\".new\")).new(code)\nview.result",
  "a name in a hash of one string" => "names = Hash[*\"erb/ERB\".split(\"/\")]\nObject.const_get(names[\"erb\"]).new(code)\nview.result",
  "code in a local" => "code = \"ERB.new(text)\"\n@t = eval(code)\nview.result",
  "code in a constant, run by a method object" => "CODE = \"@t = ERB.new(text)\"\nmethod(:eval).call(CODE)\nview.result",
  "code in a constant that a class runs" => "CODE = \"@t = ERB.new(text)\"\nKept.class_eval(CODE)\nview.result",
  "code that a file holds" => "File.write(\"a.rb\", \"T = ERB.new(text)\")\nload \"./a.rb\"\nview.result",
  "code that a shell runs" => "`ruby -e 'ERB.new(text).run'`\nview.result",
  "code for instance_exec by a send" => "CODE = \"@t = ERB.new(text)\"\nview.public_send(:instance_eval, CODE)\nview.result",
  "code in a second name of eval" => "alias run_code eval\nrun_code(\"@t = ERB.new(text)\")\nview.result",
  "code for TOPLEVEL_BINDING" => "TOPLEVEL_BINDING.eval(\"@t = ERB.new(text)\")\nview.result",
  "code for a template's method" => "RubyVM::InstructionSequence.compile(\"T = ERB.new(text)\").eval\nview.result",
  "a def's code" => "ERB_CODE = \"def t = ERB.new(text)\"\nKept.module_eval ERB_CODE\nview.result",
  "a text for people" => "puts \"Style: ERB\"\nview.result",
  "a heredoc's word" => "erb_template <<~ERB\n  <b></b>\nERB\nview.result",
  "a heredoc of code" => "Kept.class_eval <<~CODE\n  def t = ERB.new(text)\nCODE\nview.result",
  "a heredoc of names" => "NAMES = <<~TEXT.lines.map(&:strip)\n  ERB\n  Haml\nTEXT\nObject.const_get(NAMES.first).new(code)\nview.result",
  "a settings text" => "NAMES = YAML.load(\"engine: ERB\")\nObject.const_get(NAMES[\"engine\"]).new(code)\nview.result"
}.freeze
TEXTS.each do |name, text|
  box = "class Box\n  def x = 1\nend\n"
  counted = Sigfactory::Redefined.places([["a.rb", "#{box}#{text}\n"]].then { ARGV.include?("--pairs") ? _1 : _1.to_h }).key?(["a.rb", 2])
  puts "#{counted ? "counted" : "let go "}  #{name}"
end
