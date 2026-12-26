# frozen_string_literal: true

require "test_helper"

# A module of a test's file that a line at the top of the file mixes into a
# class or a module of a library: self is one of those in its defs.
class MixedSelvesShopTest < Minitest::Test
  TESTS = {
    "test/integration/late_test.rb" => <<~'RUBY',
      require "test_helper"

      module LateHealth
        def show
          head :ok
          haed :ok # wrong
          super
        end
      end

      Rails::HealthController.prepend LateHealth
    RUBY
    "test/integration/twice_test.rb" => <<~'RUBY',
      require "test_helper"

      module Twice
        def show
          head :ok # wrong
          response_body # wrong
        end
      end

      Rails::HealthController.include Twice
      Rails::Application.prepend Twice
    RUBY
    "test/integration/held_test.rb" => <<~'RUBY',
      require "test_helper"

      module Held
        def show = head(:ok) # wrong
      end

      class HeldTest < ActiveSupport::TestCase
        include Held
      end

      Rails::HealthController.prepend Held
    RUBY
    "test/integration/free_test.rb" => "require \"test_helper\"\n\nmodule Free\n  def show = head(:ok) # wrong\nend\n"
  }.freeze

  def test_self_in_a_module_that_a_line_mixes_in
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      TESTS.each { |path, text| Probe.write(dir, path, text) }
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", *TESTS.keys)
      wrong = TESTS.flat_map { |path, text| text.lines.each_index.select { text.lines[_1].include?("# wrong") }.map { "#{path}:#{_1 + 1}" } }
      assert_equal wrong.sort, out.scan(/^(test\S+:\d+):\d+: \[error\]/).flatten.uniq.sort, out + err
    end
  end
end
