# frozen_string_literal: true

require "test_helper"
require "json"
require "tmpdir"

# Which bodies the result of a method takes in a whole project: those that may
# answer in its place, and none that stand behind it. test/probes/family-results
# holds the ways code can put another body ahead.
class FamilyResultsTest < Minitest::Test
  SOURCE = <<~RUBY
    module Marked
      def mark = :module
    end
    module Kept
      def kept = :module
    end
    class Base
      include Kept
      def title = raise(NotImplementedError)
      def label = :base
    end
    class Page < Base
      include Marked
      def title = "page"
      def label = "page"
      def mark = "page"
      def kept = "page"
      def to_s = :page
    end
    class Note < Base
      def title = 1
      def label = :note
    end
    module Ahead
      def step = :ahead
    end
    class Crate
      prepend Ahead
      def step = "crate"
    end
    class Object
      def far = :object
      def self.near = :object
    end
    class Base
      def far = "base"
      def self.near = "base"
    end
  RUBY

  def test_a_method_takes_the_bodies_that_may_answer_ahead_of_it
    Dir.mktmpdir do |root|
      Probe.write(root, "desk.gemspec", 'Gem::Specification.new { |s| s.name = "desk" }')
      Probe.write(root, "lib/desk.rb", SOURCE)
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      types = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods").to_h { ["#{_1["owner"]}##{_1["name"]}", _1["type"]] }
      expected = {
        "::Base#title" => "::Integer | ::String", "::Page#title" => "::String", "::Note#title" => "::Integer",
        "::Base#label" => "::String | ::Symbol", "::Page#label" => "::String",
        "::Marked#mark" => "::String | ::Symbol", "::Page#mark" => "::String",
        "::Kept#kept" => "::String | ::Symbol", "::Page#kept" => "::String",
        "::Page#to_s" => "::Symbol",
        "::Ahead#step" => "::Symbol",
        "::Base#far" => "::String", "::Object#far" => "::String | ::Symbol"
      }
      assert_equal expected, types.slice(*expected.keys)
    end
  end
end
