# frozen_string_literal: true

require "test_helper"

# Which pages may be read as the Ruby they compile to, and which texts may run
# code that a page prints (PrintedCode). test/raise_ends_test.rb and
# test/probes/raising-templates hold the way to the types.
class PrintedCodeTest < Minitest::Test
  PC = Sigfactory::PrintedCode

  def test_a_guard_page_says_nothing_outside_its_tags
    assert PC.guard?("<%= form_with do |form| %>\n  <% raise TypeError unless form %>\n<% end %>\n")
    assert PC.guard?("<%- fail if @x -%>")
    ["<% raise if @x %>\n<<NOTE\ntext\nNOTE\n", "<p><% raise if @x %></p>", "<% raise if @x %><%% 1 %>", "<%= name %>", "<% x = 1; raise %>"].each { refute PC.guard?(_1), _1 }
  end

  RUNS = [
    'load "tmp/generated.rb"', 'Kernel.load("tmp/generated.rb")', "load path", 'load Rails.root.join("tmp/generated.rb")',
    'require "./tmp/generated"', "require path", 'require "#{folder}/generated"', 'require_relative "../tmp/generated"', "autoload :Generated, path",
    "send(:load, path)", 'Kernel.public_send("load", path)', "%w[a].each(&method(:load))", '$LOAD_PATH.unshift("tmp")', '$: << "tmp"',
    "eval(source)", "Order.class_eval(source)", 'Order.class_eval("#{source}")', "TOPLEVEL_BINDING.eval(source)", "Order.instance_eval source, path",
    "RubyVM::InstructionSequence.compile(source).eval", "ERB.new(source).result", "render inline: source", 'render :inline => source',
    'File.write(Rails.root.join("app/models/generated.rb"), source)', 'File.open("app/models/generated.rb", "w") { |file| file << source }', 'FileUtils.cp(path, "lib/generated.rb")'
  ].freeze
  STAYS = [
    'load "lib/known.rb"', 'load Rails.root.join("lib/known.rb").to_s', 'load Gem.bin_path("rake", "rake")', "Page.load(ordered)", "relation.load",
    'require "json"', 'require "rails_ext/#{File.basename(path)}"', 'require_relative "known"', 'require File.expand_path("../lib/known", __FILE__)',
    "params.require(:order)", "Bundler.require(*Rails.groups)", 'Order.class_eval "def #{name} = 1"', "Order.class_eval { def a = 1 }",
    "ERB::Util.html_escape(source)", 'File.write("app/models/a.rb", "class A; end")', 'File.write("notes.txt", source)', "render partial: name", "File.open(path)"
  ].freeze

  def test_what_may_run_code_that_no_text_holds
    RUNS.each { assert PC.run?({ "lib/known.rb" => "1", "lib/a.rb" => _1 }), _1 }
    STAYS.each { refute PC.run?({ "lib/known.rb" => "1", "lib/a.rb" => _1 }), _1 }
  end
end
