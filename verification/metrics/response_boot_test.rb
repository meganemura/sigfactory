# frozen_string_literal: true

# Run in a disposable Shop copy with its bundle.
require_relative "../../test/test_helper"

class ResponseBootTest < Minitest::Test
  def test_boot_and_drift
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p("#{dir}/app/controllers")
      File.write("#{dir}/app/controllers/sample_controller.rb", "class SampleController < ActionController::Base; end")
      script = <<~'RUBY'
        require "action_controller"
        require ARGV.fetch(0)
        before = ResponseBoot.new
        require_relative "config/environment"
        raise unless before.check(SampleController) == :unchanged
        controller = SampleController.new
        collector = ActionController::MimeResponds::Collector.new([])
        raise unless before.live(controller, collector) == :unchanged
        collector.define_singleton_method(:html) {}
        raise unless before.check(SampleController) == :unchanged
        raise unless before.live(controller, collector) == :html
        controller.define_singleton_method(:respond_to) {}
        raise unless before.live(controller, collector) == :controller
        cases = {
          controller: -> { SampleController.prepend(Module.new { def respond_to(*) = nil }) },
          new: -> { ActionController::MimeResponds::Collector.define_singleton_method(:new) {} },
          custom: -> { ActionController::MimeResponds::Collector.define_method(:custom) {} },
          response: -> { ActionController::MimeResponds::Collector.prepend(Module.new { def response = nil }) },
          html: -> { AbstractController::Collector.define_method(:html) {} },
          json: -> { ActionController::MimeResponds::Collector.send(:private, :json) },
          rss: -> { ActionController::MimeResponds::Collector.define_method(:rss) {} },
          mime: -> { Mime::Type.unregister(:rss) }
        }
        cases.each do |reason, change|
          pid = fork do
            change.call
            observed = before.check(SampleController)
            raise "#{reason} got #{observed}" unless observed == reason
            exit! 0
          end
          raise reason.to_s unless Process.wait2(pid).last.success?
        end
        puts cases.size
      RUBY
      file = File.expand_path("response_boot.rb", __dir__)
      out, err, status = Open3.capture3(Shop::UNBUNDLED, "bundle", "exec", "ruby", "-e", script, file,
                                        chdir: dir, unsetenv_others: true)
      assert status.success?, err
      assert_equal "8", out.strip
    end
  end
end
