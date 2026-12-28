# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "json"

# Code from outside the project is taken to change no type
# (ClosedWorld::OUTSIDE), so a load of a path that no text settles is read
# as a require is where the types come from bodies.
class OutsideCodeTest < Minitest::Test
  BOX = "class Box\n  def x = 1\nend\n"
  LOAD = "def settings(path) = load(path)\n"

  def places(text, more = {}) = Sigfactory::Redefined.from_bodies { Sigfactory::Redefined.places({ "lib/box.rb" => BOX + text }.merge(more)) }

  def test_a_load_replaces_no_method_for_the_types_from_bodies_alone
    assert_empty places(LOAD)
    assert_empty places("Kernel.send(:load, path)\n")
    assert_includes Sigfactory::Redefined.places({ "lib/box.rb" => BOX + LOAD }).keys, ["lib/box.rb", 2]
    assert_empty places(LOAD), "what was read outside the block is not kept for it"
  end

  # The project's own code gets no premise.
  def test_a_load_counts_where_the_project_writes_the_code
    [
      'File.write(path, "class Box; def x = 2; end")', 'File.write(path, "class #{name}; def x = 2; end")', 'File.write(path, "def Box.x = 2")',
      'File.write(path, "Box.send(:define_method, :x) { 2 }")', 'File.write(path, "Box.attr_reader :x")', 'File.write(path, "include Late")',
      "File.write(path, <<~CODE)\n  class Box\n    def x = 2\n  end\nCODE", 'File.write(path, "class Box; make #{name}; end")', 'File.write(path, "class Box; make :x; end")', 'File.write(path, "class Box; make %w[x y]; end")',
      'File.write(path, "class Late < Box; def other = @x = 2; end")', 'File.write(path, "class Late < Box; X = 2; end")', 'File.write(path, "class Late; def go = x(2); end")', 'File.write(path, "class #{name}; end")', 'File.write(path, "class Late; def go = Box.new; end")', 'File.write(path, "class Late < Box; def initialize = super(1); end")', 'CODE = "class << Box; end"', 'CODE = "one.instance_variable_set(:@x, 2)"'
    ].each { |line| assert_includes places("#{LOAD}#{line}\n").keys, ["lib/box.rb", 2], line }
    assert_includes places(LOAD, "bin/make" => 'CODE = "class Box; def x = 2; end"').keys, ["lib/box.rb", 2], "in another text"
  end

  # A string of code that calls a method of a table gives the table no other.
  def test_a_table_stands_beside_code_that_only_calls_its_method
    send = "class Way\n  def go(on, how) = on.send({ a: :one }[how])\nend\n"
    read = ->(code) { Sigfactory::Redefined.from_bodies { Sigfactory::TableSends.of({ "lib/way.rb" => "#{send}#{LOAD}CODE = #{code.dump}\n" }) } }
    assert_equal ["lib/way.rb"], read.("class Late; def go = ENV[one].fetch(1); end").keys
    ["class Hash; def [](*) = :two; end", "class Late; fill(:[], 1); end", "class Late; fill %w[fetch]; end"].each { |code| assert_empty read.(code), code }
  end

  # The string may lie in parts that are no Ruby by themselves.
  def test_a_part_of_a_string_of_code_counts
    [
      'File.write(path, "class Box; " + "def x = 2; end")', 'File.write(path, ["class Box", "def x = 2", "end"].join("\n"))', 'File.write(path, "cl" + "ass Box; de" + "f x = 2; end")',
      'io << "class Box\n"; io << "  def x(\n"; io << ") = 2\nend\n"', 'head = "class Box; "; File.write(path, head + "def #{name} = 2; end")', 'File.write(path, "class Box; def " + name + " = 2; end")',
      'File.write(path, "class Box; def " + name); File.write(path, " = 2; end")', 'File.write(path, "class Box; alias x " + name)', 'File.write(path, [*head, "class Box", "@x = 2", "end"].join("\n"))',
      'File.write(path, ["class Box", *rest].join("\n")); rest = ["make :x"]', 'File.write(path, "Box.define_method(:x) {" + body)', 'File.write(path, "class Box; def y = 2; end".sub("y", name))',
      'CODE = "class Box; def y = 2; end"; File.write(path, CODE.tr("y", "x"))', 'File.write(path, ERB.new("class <%= name %>\n  def y = 2\nend\n").result)', 'File.write(path, "class Late < Box; def go = " + "Box.new(2); end")',
      'File.write(path, format("class Box; def %s = 2; end", name))', 'File.write(path, "class Box; def %<name>s = 2; end" % { name: })', 'File.write(path, format("class %s; make :x; end", name))'
    ].each { |line| assert_includes places("#{LOAD}#{line}\n").keys, ["lib/box.rb", 2], line }
    assert_includes places("#{LOAD}HEAD = \"class Box; \"\n", "lib/tail.rb" => "TAIL = [\"  def x(\", \") = 2\"]\n").keys, ["lib/box.rb", 2], "in two texts"
    ['File.write(path, ["class #{name} < Todos", "  def pick(one)", "    one", "  end", "end"].join("\n"))', 'File.write(path, "class Todos; " + "def pick(one) = one; end")',
     'File.write(path, ["class #{name}", *rest]); puts "no such file: #{name}", "the new one", "Order.new(1)", "a = 1"', 'puts "unknown class #{name} in #{path}", "a def of its own", "class"',
     '["class #{name}", "  def #{body}: (#{given}) -> void", "end"]'].each { |line| assert_empty places("#{LOAD}#{line}\n"), line }
  end

  def test_other_strings_say_nothing
    ['puts "every class that you include"', 'puts "attr_reader #{name}: #{type}"', 'File.write(path, "Crate.config do |c|\n  c.rate = 2\nend\n")', "x = \"\\xFF class\"",
     'File.write(path, "class Todos; def pick(one) = one; end")'].each do |line|
      assert_empty places("#{LOAD}#{line}\n"), line
    end
  end

  def test_the_other_ways_to_run_a_file_still_count
    ["load(path, Late)", "eval(File.read(path))", "Box.class_eval(File.read(path))", "method(:load).call(path)"].each do |line|
      assert_includes places("#{line}\n").keys, ["lib/box.rb", 2], line
    end
  end

  def test_a_file_of_the_project_counts_for_what_it_says
    assert_includes places(LOAD, "lib/late.rb" => "class Box\n  def x = 2\nend\n").keys, ["lib/box.rb", 2]
  end

  # The file of a computed path, run as a template at the top level, is that
  # file loaded.
  def test_a_template_of_a_file_is_a_load_of_it
    ["ERB.new(File.read(path)).result", "ERB.new(File.read(path), trim_mode: \"-\").result", "ERB.new(::File.read(path)).result_with_hash(one)", "::ERB.new(File.read(path)).run"].each do |line|
      assert_empty places("def render(path, one) = #{line}\n"), line
      assert_includes Sigfactory::Redefined.places({ "lib/box.rb" => "#{BOX}def render(path, one) = #{line}\n" }).keys, ["lib/box.rb", 2], line
    end
    ["ERB.new(File.read(path)).result(binding)", "ERB.new(File.read(path)).run(binding)", "ERB.new(File.read(\"a.erb\")).result", "ERB.new(path).result", "ERB.new(File.read(path)).def_method(Box, \"x\")", "Erubi::Engine.new(File.read(path)).result"].each do |line|
      assert_includes places("def render(path) = #{line}\n").keys, ["lib/box.rb", 2], line
    end
    assert_includes places("def render(path) = ERB.new(File.read(path)).result\n", "lib/file.rb" => "module File\n  def self.read(_) = \"\"\nend\n").keys, ["lib/box.rb", 2], "File of the project"
    assert_includes places("def render(path) = ERB.new(File.read(path)).result\nFile.write(path, \"class Box; def x = 2; end\")\n").keys, ["lib/box.rb", 2], "code of the project"
    assert_equal [["lib/box.rb", 1]], Sigfactory::ComputedFiles.of({ "lib/box.rb" => "def render(path) = ERB.new(File.read(path)).result\n" })
  end

  # A template the project writes in tags is no Ruby as a whole, so no name is
  # read from it, and it keeps every template of a computed path.
  def test_a_template_the_project_writes_keeps_the_barrier
    render = "def render(path) = ERB.new(File.read(path)).result\n"
    ["File.write(path, \"<% class Box %><% def x = nil %><% end %>\")", "File.write(path, \"<% def x = nil\" + \" %>\")",
     "File.write(path, <<~T)\n  <%= Box.send(:define_method, :x) { nil } %>\nT"].each do |line|
      assert_includes places("#{render}#{line}\n").keys, ["lib/box.rb", 2], line
    end
    assert_empty places("#{render}File.write(path, \"<% if one %><%= title.class %><% end %>\")\n")
    assert_includes places("def render(path) = ERB.new(File.read(path), trim_mode: \"%\").result\n").keys, ["lib/box.rb", 2]
    assert Sigfactory::WrittenCode.tagged?("class: 1 <% def x = nil %>")
    refute Sigfactory::WrittenCode.tagged?("<%# def x %><%% def y %><div class=\"a\">")
    assert_includes Sigfactory::Redefined.from_bodies(templated: true) { Sigfactory::Redefined.places({ "lib/box.rb" => "#{BOX}#{render}" }).keys }, ["lib/box.rb", 2]
  end

  # The lines that may run code the project made, for a person to read.
  def test_the_lines_that_run_a_file_by_a_computed_path
    lines = ->(text, more = {}) { Sigfactory::ComputedFiles.of({ "lib/box.rb" => text }.merge(more)) }
    ["load(path)", "Kernel.load(path)", "send(:load, path)", "require path", "require \"box/\#{name}\"", "require_relative name", "Kernel.require(path)", "Kernel.send(:require, path)", "send(\"require\", path)", "send(\"load\", path)", "Kernel.public_send(\"require_relative\", path)", "box.__send__(\"require\", path)", "box&.send(:require, path)", "box.send(\"load\", path)", "load(path, Late)", "Dir[path].each { |file| require file }"].each do |line|
      assert_equal [["lib/box.rb", 2]], lines.("\n#{line}\n"), line
    end
    ["load \"late.rb\"", "require \"json\"", "require_relative \"late\"", "box.require(path)", "require", "send(\"require\", \"json\")", "send(\"required\", path)", "send(name, path)", "box.load(path)"].each { |line| assert_empty lines.("#{line}\n"), line }
    assert_empty lines.("require File.join(__dir__, \"late\")\n", "lib/late.rb" => "")
  end

  # The command prints what the types take for granted, and a project that
  # says it does not hold gets none of them.
  def test_the_premise_has_a_name_and_can_be_taken_back
    Dir.mktmpdir do |dir|
      write = ->(path, text) { File.write(File.join(dir, path).tap { FileUtils.mkdir_p(File.dirname(_1)) }, text) }
      write.("crate.gemspec", "Gem::Specification.new { |s| s.name = \"crate\"; s.version = \"1\"; s.summary = \"Invented\"; s.authors = [\"Nobody\"] }\n")
      write.("lib/box.rb", BOX + LOAD)
      write.("Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      write.("config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      run = lambda do |*arguments|
        status, out, err = Shop.sigfactory(dir, *arguments)
        assert_equal 0, status, out + err
        out
      end
      run.("rbs")
      signature = -> { Dir[File.join(dir, "sig/sigfactory/**/*.rbs")].map { File.read(_1) }.join }
      assert_match(/def x: .* -> ::Integer$/, signature.call)
      rows = run.("assumed", "--json").lines.map { JSON.parse(_1) }
      row = rows.find { _1["assumed"] == Sigfactory::ClosedWorld::OUTSIDE } or flunk rows.inspect
      assert_match(/\A\d+ types? from the code of methods\z/, row.fetch("method"))
      assert_equal [["lib/box.rb", 4]], rows.select { _1["assumed"] == Sigfactory::ClosedWorld::OUTSIDE && _1.key?("path") }.map { _1.values_at("path", "line") }

      write.("config/sigfactory.rb", "Sigfactory.infer_types = true\nSigfactory.does_not_hold #{Sigfactory::ClosedWorld::OUTSIDE.inspect}\n")
      run.("rbs")
      assert_match(/def x: .* -> untyped$/, signature.call)
      refute_includes run.("assumed"), "outside code:"
    end
  end
end
