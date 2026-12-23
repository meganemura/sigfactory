# frozen_string_literal: true

# Asks the rule that reads `load` which of these loads it takes for a load of
# script/x, and says so where the run would load another file or give its
# methods to another module.
# Usage: ruby -I<checkout>/lib load_forms.rb

require "sigfactory"
require "sigfactory/redefined"

LOAD = "load Rails.root.join(\"script/x.rb\").to_s"
CONFIG = "Rails.application.config"
FORMS = {
  "control: the root" => [LOAD, true],
  "control: the file's own folder" => ["load File.expand_path(\"../script/x.rb\", __dir__)", true],
  "control: a wrap of its own" => ["#{LOAD}, true", true],
  "a module that takes the defs" => ["#{LOAD}, Kit", false],
  "a module, the file's own folder" => ["load(File.expand_path(\"../script/x.rb\", __dir__), Kit)", false],
  "a stub of the root" => ["Rails.stub(:root, OTHER) { #{LOAD} }", false],
  "a stub of the configuration's root" => ["#{CONFIG}.stubs(:root).returns(OTHER)\n#{LOAD}", false],
  "rspec, the configuration's root" => ["allow(#{CONFIG}).to receive(:root).and_return(OTHER)\n#{LOAD}", false],
  "minitest, the configuration's root" => ["#{CONFIG}.stub(:root, OTHER) { #{LOAD} }", false],
  "a method of the configuration" => ["#{CONFIG}.define_singleton_method(:root) { OTHER }\n#{LOAD}", false],
  "a def on the configuration" => ["config = #{CONFIG}\ndef config.root = OTHER\n#{LOAD}", false],
  "a module on the configuration" => ["module Moved\n  def root = OTHER\nend\n#{CONFIG}.extend(Moved)\n#{LOAD}", false],
  "the class of the configuration" => ["class Rails::Engine::Configuration\n  def root = OTHER\nend\n#{LOAD}", false],
  "the class of the configuration, prepended" => ["module Moved\n  def root = OTHER\nend\nRails::Engine::Configuration.prepend(Moved)\n#{LOAD}", false],
  "a writer of the root" => ["#{CONFIG}.root = OTHER\n#{LOAD}", false],
  "a writer of the root by send" => ["#{CONFIG}.public_send(:root=, OTHER)\n#{LOAD}", false],
  "another application" => ["Rails.application = Other.instance\n#{LOAD}", false],
  "another application's class" => ["Rails.app_class = Other\n#{LOAD}", false],
  "another configuration" => ["Rails.application.config = Other.new\n#{LOAD}", false],
  "a variable of the application" => ["Rails.application.instance_variable_set(:@config, OTHER)\n#{LOAD}", false],
  "stub_const File" => ["stub_const(\"File\", Fake)\nload File.expand_path(\"../script/x.rb\", __dir__)", false],
  "stub_const Rails" => ["stub_const(\"Rails\", Fake)\n#{LOAD}", false],
  "a constant File by const_set" => ["Box.const_set(:File, Fake)\nclass Box\n  load File.expand_path(\"../script/x.rb\", __dir__)\nend", false],
  "class << File" => ["class << File\n  def expand_path(*) = OTHER\nend\nload File.expand_path(\"../script/x.rb\", __dir__)", false],
  "a def on File" => ["def File.expand_path(*) = OTHER\nload File.expand_path(\"../script/x.rb\", __dir__)", false],
  "a stub of File" => ["File.stubs(:expand_path).returns(OTHER)\nload File.expand_path(\"../script/x.rb\", __dir__)", false],
  "any instance of Pathname" => ["Pathname.any_instance.stubs(:join).returns(OTHER)\n#{LOAD}", false],
  "Pathname with another join" => ["Pathname.prepend(Moved)\n#{LOAD}", false],
  "another to_s of a path" => ["class Pathname\n  def to_s = OTHER\nend\n#{LOAD}", false],
  "an own __dir__" => ["def __dir__ = OTHER\nload File.expand_path(\"../script/x.rb\", __dir__)", false],
  "a File in a namespace" => ["module Kit\n  class File\n  end\n  load File.expand_path(\"../script/x.rb\", __dir__)\nend", false],
  "code in a string" => ["instance_eval(\"load File.expand_path('../script/x.rb', __dir__)\", OTHER)", false]
}.freeze

FORMS.each do |name, (text, same)|
  texts = { "lib/run.rb" => "#{text}\n", "script/x.rb" => "def go = :s\n" }
  held = Sigfactory::Redefined.definitions(texts).any? { _1.names.nil? && _1.path == "lib/run.rb" && _1.label.include?("load") }
  verdict = if same then held ? "held (loss)" : "ok" else held ? "ok, held" : "MISS" end
  puts format("%-10s %s", verdict, name)
end
