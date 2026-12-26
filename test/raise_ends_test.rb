# frozen_string_literal: true

require "test_helper"

# Whether an exit that ends with raise gives no value (Workspace#raise_ends),
# through the command on a plain project: each of the two names is asked about
# over every file, then whose method the def is. test/probes/raising-ends
# holds the forms.
class RaiseEndsTest < Minitest::Test
  GATE = <<~'APP'
    class Gate
      def initialize(shut) = @shut = shut

      def pass
        raise ArgumentError, "shut" if @shut
      end

      def label
        if @shut
          fail "shut"
        else
          "open"
        end
      end
    end
  APP

  def test_an_exit_that_raises_gives_no_value
    assert_equal({ "pass" => "nil", "label" => "::String" }, results({ "lib/gate.rb" => GATE }))
  end

  def test_a_raise_of_the_apps_own_anywhere_keeps_its_exits_untyped
    own = "module Quiet\n  def raise(*) = :kept\nend\n"
    assert_equal({ "pass" => nil, "label" => "::String" }, results({ "lib/gate.rb" => GATE, "lib/quiet.rb" => own }))
    spelled = "class Quiet\n  config_accessor :raise, :fail\nend\n"
    assert_equal({ "pass" => nil, "label" => nil }, results({ "lib/gate.rb" => GATE, "lib/quiet.rb" => spelled }))
    run = "class Quiet\n  class_eval \"config_accessor :raise\"\nend\n"
    assert_equal({ "pass" => nil, "label" => "::String" }, results({ "lib/gate.rb" => GATE, "lib/quiet.rb" => run }))
  end

  # Thread#raise returns, and a Thread may include the module.
  def test_a_module_or_a_superclass_nobody_names_keeps_the_exits_untyped
    [GATE.sub("class Gate", "module Gate"), GATE.sub("class Gate", "class Gate < DelegateClass(Thread)")].each do |gate|
      assert_equal({ "pass" => nil, "label" => nil }, results({ "lib/gate.rb" => gate }))
    end
  end

  # Ruby reads `% raise ` in the written text of a page as the string "raise",
  # which took the types from every exit that raises in the app. Each page is
  # asked about alone, as the names that it leaves to Kernel.
  GUARD = "<p>\n  <% raise TypeError unless Order === @order %>\n  <% fail if @order.nil? %>\n</p>\n"
  PAGES = {
    "app/views/orders/guard.html.erb" => [GUARD, %w[raise fail]],
    "app/views/orders/made.html.erb" => ["#{GUARD}<% Order.define_method(:raise) { |*| 1 } %>\n", %w[fail]],
    "app/views/orders/opened.html.erb" => ["#{GUARD}<% class Order; def fail(*) = 1; end %>\n", %w[raise]],
    "app/views/orders/run.html.erb" => ["#{GUARD}<% Order.class_eval(\"attr_reader :raise\") %>\n", %w[fail]],
    # A page that starts with code and not with markup is read as written
    # too, since code may load what it writes out, with a name that a tag cuts.
    "app/views/orders/cut.html.erb" => ["<% raise TypeError if @x %>\nOrder.define_method(:rai<%= 's' %>e) { |*| 1 }\n", %w[fail]],
    # No handler gives these their Ruby. Code may load what the first writes
    # out, and an apostrophe in the second opens a string for Ruby.
    "lib/written/order.rb.erb" => ["<% raise if ENV[\"PLAIN\"] %>\nclass Order\n  def fail(*) = 1\nend\n", []],
    "lib/written/note.txt.erb" => ["It isn't here\n<% Order.define_method(:raise) { |*| 1 } %>\n", %w[fail]],
    "lib/written/guard.txt.erb" => [GUARD, %w[raise fail]]
  }.freeze

  def test_a_template_counts_by_the_ruby_in_it
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      PAGES.each { |path, (text, _)| write(dir, path, text) }
      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, err
      facts = Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))
      assert_equal PAGES.keys.grep(/\Aapp/).sort, facts.templates.select(&:code).map(&:path)
      PAGES.each_key { File.delete(File.join(dir, _1)) }

      PAGES.each do |path, (text, free)|
        write(dir, path, text)
        assert_equal free, Sigfactory::Raises.free(Sigfactory::Workspace.new(dir).names_beside([], facts)), path
        File.delete(File.join(dir, path))
      end
    end
  end

  # Active Record mixes a private module into each model, which nothing
  # declares. The booted app says whose raise the model answers, but not for
  # a class of a library that a text opens.
  def test_the_booted_app_says_whose_raise_a_class_with_an_unknown_module_answers
    facts = Shop.facts.with(namespaces: Shop.facts.namespaces.map { _1.name == "Order" ? _1.with(includes: [*_1.includes, "Hidden::Part"]) : _1 })
    owners = lambda do |given|
      booted = (given.namespaces + given.outside.map(&:namespace)).to_set(&:name)
      Sigfactory::Signatures::Writer.new(given, Shop.declarations, Shop.outlines, files: false)
        .raising_owners(booted, Sigfactory::Raises.lines({}), Set.new).select { |name, _| name == "Order" }.map(&:last).sort
    end

    assert_equal %i[instance singleton], owners.(facts)
    assert_equal %i[singleton], owners.(facts.with(other_raises: ["Order#raise"]))
    opened = facts.with(outside: [*facts.outside, facts.outside.first.with(namespace: facts.namespaces.find { _1.name == "Order" })])
    assert_equal %i[singleton], owners.(opened)
  end

  private

  def write(dir, path, text)
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), text)
  end

  # The type each method of Gate gets, by name.
  def results(files)
    Dir.mktmpdir do |root|
      File.write(File.join(root, "probe.gemspec"), "Gem::Specification.new { |s| s.name = 'probe' }")
      FileUtils.mkdir_p(File.join(root, "lib"))
      files.each { |path, text| File.write(File.join(root, path), text) }
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      rows = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods")
      rows.select { _1["owner"] == "::Gate" && %w[pass label].include?(_1["name"]) }.to_h { [_1["name"], _1["type"]] }
    end
  end
end
