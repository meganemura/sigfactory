# frozen_string_literal: true

require "test_helper"

# An integration test hands the public methods of its session on.
class IntegrationSessionShopTest < Minitest::Test
  TESTS = {
    "test/integration/host_test.rb" => <<~'RUBY',
      require "test_helper"

      class HostTest < ActionDispatch::IntegrationTest
        test "a host" do
          host! "shop.example"
          https!
          hots! "shop.example" # wrong
        end
      end
    RUBY
    "test/integration/lower_test.rb" => "require \"test_helper\"\n\nclass LowerTest < HostTest\n  test(\"a\") { host! \"shop.example\" }\nend\n",
    "test/models/plain_test.rb" => "require \"test_helper\"\n\nclass PlainTest < ActiveSupport::TestCase\n  test(\"a\") { host! \"shop.example\" } # wrong\nend\n"
  }.freeze

  def test_a_name_of_the_session
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      TESTS.each { |path, text| Probe.write(dir, path, text) }
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", *TESTS.keys)
      wrong = TESTS.flat_map { |path, text| text.lines.each_index.select { text.lines[_1].include?("# wrong") }.map { "#{path}:#{_1 + 1}" } }
      assert_equal wrong, out.scan(/^(test\S+:\d+):\d+: \[error\]/).flatten.uniq, out + err
    end
  end
end
