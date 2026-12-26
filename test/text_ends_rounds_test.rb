# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class TextEndsRoundsTest < Minitest::Test
  # A list that a def changes puts every line of it in doubt. The text of the
  # last line stands apart from that, and a replacement does not.
  def test_a_def_whose_text_says_what_it_gives_keeps_its_type
    skip "scarp results unavailable" unless Sigfactory::ScarpProject.results_supported?

    Dir.mktmpdir do |root|
      Probe.write(root, "told.gemspec", 'Gem::Specification.new { |s| s.name = "told" }')
      Probe.write(root, "lib/told.rb", <<~SOURCE)
        class Told
          def settled
            list = [1]
            [1].each { list << "a" }
            return if list.empty?
            "done"
          end

          def doubted
            list = [1]
            [1].each { list << "a" }
            list.last
          end

          def replaced
            list = [1]
            [1].each { list << "a" }
            "done"
          end
        end
        Told.define_method(:replaced) { 1 }
      SOURCE
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      rbs = File.read(File.join(root, "sig/sigfactory/told.rbs"))
      assert_match(/def settled: .* -> \(?::String(?: \| nil\)?|\?)$/, rbs)
      assert_match(/def doubted: .* -> untyped$/, rbs)
      assert_match(/def replaced: .* -> untyped$/, rbs)
    end
  end
end
