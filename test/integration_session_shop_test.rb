# frozen_string_literal: true

require "test_helper"

# An integration test hands the public methods of its session on.
class IntegrationSessionShopTest < Minitest::Test
  TESTS = {
    "test/integration/host_test.rb" => <<~'RUBY',
      require "test_helper"

      class ActionDispatch::IntegrationTest
        include ActionMailer::TestHelper
        def parcel_class = URI::Generic
      end

      class HostTest < ActionDispatch::IntegrationTest
        test "a host" do
          host! "shop.example"
          https!
          hots! "shop.example" # wrong
        end
      end
    RUBY
    "test/jobs/queue_test.rb" => <<~'RUBY',
      require "test_helper"

      class QueueTest < ActiveSupport::TestCase
        include ActiveJob::TestHelper

        test "a queued job" do
          assert_enqueued_jobs 1
          assert_enqued_jobs 1 # wrong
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
      Probe.write(dir, "app/controllers/streams_controller.rb", <<~APP)
        class StreamsController < ActionController::Base
          include ActionController::Live

          def stream = head(:ok)
        end
      APP
      Probe.write(dir, "app/jobs/parcel_job.rb", "class ParcelJob < ActiveJob::Base\nend\n")
      TESTS.each { |path, text| Probe.write(dir, path, text) }
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", *TESTS.keys)
      wrong = TESTS.flat_map { |path, text| text.lines.each_index.select { text.lines[_1].include?("# wrong") }.map { "#{path}:#{_1 + 1}" } }
      assert_equal wrong, out.scan(/^(test\S+:\d+):\d+: \[error\]/).flatten.uniq, out + err
      # The helper makes the session available to the tests, but its
      # public substitutes for the private streaming methods must never
      # count as controller actions of the app.
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      actions = facts.controllers.find { _1.name == "::StreamsController" }.actions
      assert_includes actions, "stream"
      refute_includes actions, "new_controller_thread"
      refute_includes actions, "clean_up_thread_locals"
      base = File.read(File.join(dir, "sig/sigfactory/active_job/base.rbs"))
      refute_includes base, "ActiveJob::TestHelper::TestQueueAdapter"
    end
  end
end
