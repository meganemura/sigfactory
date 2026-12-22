# frozen_string_literal: true

require "test_helper"
require_relative "boot_gate"
require "open3"
require "rbs"

class CollectorDispatch < Minitest::Test
  def test_replay
    modes = ENV["READER_FILES"] == "1" ? %w[rb rules] : %w[plain prepend direct reload]
    modes = %w[glob] if ENV["READER_FILES"] == "glob"
    modes = %w[attach] if ENV["READER_FILES"] == "attach"
    modes = %w[send] if ENV["READER_FILES"] == "send"
    modes = %w[composed] if ENV["READER_FILES"] == "composed"
    modes = %w[reduce] if ENV["READER_FILES"] == "reduce"
    gate = ENV["READER_GATE"]
    modes = %w[reload] if gate
    modes.each do |mode|
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        replace = case mode
                  when "plain" then "nil"
                  when "direct", "rb", "rules", "glob" then "ActionController::MimeResponds::Collector.define_singleton_method(:new) { |*| 7 }"
                  when "prepend", "reload" then "ActionController::MimeResponds::Collector.singleton_class.prepend(OddFactory)"
                  when "attach", "send" then "ActionController::MimeResponds::Collector.singleton_class.#{mode}(OddFactory)"
                  when "composed" then "ActionController::MimeResponds::Collector.singleton_class.relay(:attach, OddFactory)"
                  when "reduce" then "[ActionController::MimeResponds::Collector.singleton_class, OddFactory].reduce(:prepend)"
                  end
        if mode == "glob"
          Probe.write(root, "vendor/crating/factory.rules", replace)
          replace = "Dir[Rails.root.join('vendor/crating/*.rules').to_s].each { |file| load file }"
        elsif %w[rb rules].include?(mode)
          path = "lib/factory.#{mode}"
          Probe.write(root, path, replace)
          replace = "load Rails.root.join(#{path.dump})"
        elsif mode == "reload"
          body = gate ? BootGate.source(gate, :late_factory, replace) : "return unless Thread.current[:late_factory]; #{replace}"
          Probe.write(root, "config/initializers/late_factory.rb", body)
          replace = "Thread.current[:late_factory] = true; load Rails.root.join('config/initializers/late_factory.rb')"
        end
        Probe.write(root, "app/controllers/check_formats_controller.rb", <<~SRC)
          #{"module OddFactory; def new(*) = 7; end" if %w[prepend reload attach send composed reduce].include?(mode)}
          #{"class << ActionController::MimeResponds::Collector.singleton_class; alias #{mode} prepend; end" if %w[attach send].include?(mode)}
          #{"class << ActionController::MimeResponds::Collector.singleton_class; alias attach prepend; alias relay send; end" if mode == "composed"}
          class CheckFormatsController < ActionController::Base
            def observe
              #{replace}
              respond_to { |format| return format.class.name }
            end
          end
        SRC
        script = <<~SRC
          require_relative "config/environment"
          Rails.application.eager_load!
          c = CheckFormatsController.new
          c.set_request!(ActionDispatch::TestRequest.create)
          puts c.observe
        SRC
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        expected = mode == "plain" ? "ActionController::MimeResponds::Collector" : "Integer"
        assert_equal expected, out.lines.last.strip
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        rbs = File.read(File.join(root, "sig/sigfactory/action_controller/mime_responds.rbs"))
        methods = RBS::Parser.parse_signature(rbs).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
        blocks = methods.select { |m| m.name == :respond_to }.flat_map(&:overloads).filter_map { |o| o.method_type.block }
        types = blocks.map { |b| b.type.required_positionals.fetch(0).type.to_s }
        p [mode, expected, types]
        assert_equal [mode == "plain" ? "::#{expected}" : "untyped"], types, mode
      end
    end
  end
end
