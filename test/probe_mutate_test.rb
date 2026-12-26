# frozen_string_literal: true

require "test_helper"
load File.expand_path("../bin/probe-mutate", __dir__)

# bin/probe-mutate is only worth its time where an edit gives Ruby and a
# wrong type is told from a right one.
class ProbeMutateTest < Minitest::Test
  TEXT = <<~RUBY
    class Box
      def initialize(label) = @label = label
      def label = @label
      def add(count)
        @count = count.abs
        @count
      end
    end
    class Zrun
      def zgo
        Box.new("a").label
      end
    end
  RUBY

  # An edit that does not parse is dropped, so one that never parses would
  # only cost draws, and nobody would see it.
  def test_each_kind_of_edit_gives_ruby_at_some_place
    sites = ProbeMutate::Edits.sites(TEXT)
    assert_operator sites.size, :>, 40
    dead = sites.reject { |_, places| places.any? { |place| ProbeMutate::Edits.apply(TEXT, place, "3") } }
    assert_empty dead.keys
  end

  def test_a_text_is_cut_down_to_what_the_block_needs
    small = ProbeMutate::Edits.reduce(TEXT) { _1.include?("@label = label") }
    assert_includes small, "@label = label"
    refute_includes small, "@count"
  end

  def test_a_value_its_type_does_not_hold_is_named_and_a_right_one_is_not
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "sig/sigfactory")])
      File.write(File.join(root, "lib/probe.rb"), TEXT)
      File.write(File.join(root, "sig/sigfactory/box.rbs"), <<~RBS)
        class Box
          @label: ::Integer
          def label: () -> ::String
        end
      RBS
      reader, writer = IO.pipe
      pid = fork do
        reader.close
        require "rbs/test"
        ProbeMutate::Run.new(File.realpath(root)).report(writer)
      end
      writer.close
      shown = JSON.parse(reader.read)
      Process.wait(pid)
      assert_equal ["::Box@label"], shown["wrong"].map(&:first)
      assert_equal [2, 0], shown.values_at("typed", "unasked")
    end
  end
end
