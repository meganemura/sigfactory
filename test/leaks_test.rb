# frozen_string_literal: true

require "test_helper"
require "json"
require "tmpdir"

# `assumed --leaks`: what a type written by hand still takes for granted, with
# every other written type held to be true (Leaks).
class LeaksTest < Minitest::Test
  STEEPFILE = "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n"
  GEMSPEC = <<~RUBY
    Gem::Specification.new do |spec|
      spec.name = "desk"
      spec.version = "0.1.0"
      spec.summary = "An invented gem"
      spec.authors = ["Nobody"]
      spec.files = Dir["lib/**/*.rb"]
    end
  RUBY
  INFERRING = "Sigfactory.infer_types = true\n"

  # The leaks of an invented gem as [subject, kind, place, what], with what
  # the command printed beside them.
  def leaks(ruby, rbs, config: INFERRING)
    Dir.mktmpdir do |dir|
      { "desk.gemspec" => GEMSPEC, "lib/desk.rb" => ruby, "sig/hand/desk.rbs" => rbs, "Steepfile" => STEEPFILE, "config/sigfactory.rb" => config }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--json")
      written = Dir[File.join(dir, "sig/sigfactory/**/*.rbs")]
      [status, out.lines.map { JSON.parse(_1).values_at("subject", "kind", "at", "what") }, err, written]
    end
  end

  def test_a_value_with_no_type_is_followed_to_the_call_that_gives_it
    status, found, err, written = leaks(<<~RUBY, <<~RBS)
      require "json"

      class Desk
        def initialize(text)
          @data = JSON.parse(text)
        end

        def title
          "desk"
        end
      end
    RUBY
      class Desk
        @data: Hash[String, String]
        def title: () -> String
      end
    RBS
    assert_equal 0, status, err
    assert_equal [["@data of Desk", "store", "lib/desk.rb:5", "`JSON.parse(text)`: ::JSON#parse gives `untyped`"]], found
    assert_includes err, "2 types written by hand; 1 with a leak, 1 leak at 1 place"
    # A question writes no signatures into the project.
    assert_empty written
  end

  def test_a_call_that_the_checker_refuses_still_passes_its_nil
    _, found, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def label(name)
          name.upcase
        end

        def self.first_label(names)
          Desk.new.label(names.first)
        end

        def self.plain
          Desk.new.label("a")
        end
      end
    RUBY
      class Desk
        def label: (String name) -> String
        def self.first_label: (Array[String] names) -> String
      end
    RBS
    assert_includes found.select { _1.first == "name of Desk#label" }.map { _1[2] }.uniq, "lib/desk.rb:7"
  end

  def test_what_no_rule_is_asked_about_is_named
    _, found, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def join(*names)
          names.join
        end
      end
    RUBY
      class Desk
        def join: (*String names) -> String
      end
    RBS
    assert_includes found.select { _1.first.include?("names") }.map { _1[1] }, "unread"
  end

  def test_without_types_from_bodies_there_is_nobody_to_ask
    status, found, err, = leaks("class Desk\n  def size = 1\nend\n", "class Desk\n  def size: () -> Integer\nend\n", config: "Sigfactory.infer_types = false\n")
    assert_equal 2, status
    assert_empty found
    assert_includes err, "needs Sigfactory.infer_types = true"
  end
end

# Leaks.behind alone, with a rule that gives one reason at a time.
class LeaksBehindTest < Minitest::Test
  Call = Data.define(:path, :line)
  Method = Data.define(:open)
  Row = Data.define(:parameter, :reason)

  def behind(calls, unread: false, always: nil)
    Sigfactory::Leaks.behind(Method.new(open: nil), [], calls) do |_, _, left, asks_unread|
      reason = always
      reason ||= "the value passed at #{left.first.path}:#{left.first.line} is untyped" unless left.empty?
      reason ||= "a file that the check does not read names it" if unread && asks_unread
      [Row.new("name", reason)]
    end
  end

  def test_each_reason_is_named_in_its_turn
    calls = [Call.new("lib/a.rb", 1), Call.new("lib/b.rb", 2)]
    assert_equal({ "name" => ["the value passed at lib/a.rb:1 is untyped", "the value passed at lib/b.rb:2 is untyped", "a file that the check does not read names it"] }, behind(calls, unread: true))
  end

  def test_a_reason_that_stays_says_that_more_may_lie_behind_it
    assert_equal({ "name" => ["Ruby itself may call it", Sigfactory::Leaks::HIDDEN] }, behind([], always: "Ruby itself may call it"))
  end
end
