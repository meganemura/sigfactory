# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class LocalNotesRoundsTest < Minitest::Test
  # Once the checker reads the note, both writes of the local print the
  # note's type, as writes the checker follows would. The note must stay, or
  # the rounds take it away and ask for it again until they give up.
  def test_a_local_with_a_note_settles
    skip "scarp results unavailable" unless Sigfactory::ScarpProject.results_supported?

    Dir.mktmpdir do |root|
      Probe.write(root, "noted.gemspec", 'Gem::Specification.new { |s| s.name = "noted" }')
      Probe.write(root, "lib/noted.rb", <<~SOURCE)
        class Noted
          def either
            x = 1
            [1].each { x = "a" }
            x
          end

          def kept
            x = self.class.found
            x ||= self.class.spare if @on
            x
          end

          def replaced
            x = 1
            raise "x"
          rescue
            x ||= "s"
            [x].first
          end

          def self.found = [new, nil].sample
          def self.spare = "spare"

          def beside
            x = 1
            [1].each { x = "a" }
            "done"
          end
        end
      SOURCE
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      refute_match(/still changed/, err)
      rbs = File.read(File.join(root, "sig/sigfactory/noted.rbs"))
      assert_match(/def either: .* -> \(?(?:::Integer \| ::String|::String \| ::Integer)\)?$/, rbs)
      assert_match(/def beside: .* -> ::String$/, rbs)
      # The first round reads both writes before their methods have a type.
      assert_match(/def kept: .* -> \(?::Noted \| ::String \| nil\)?$/, rbs)
    end
  end
end
