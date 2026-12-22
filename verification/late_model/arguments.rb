# frozen_string_literal: true

# Run from the target checkout. Unknown calls may remain unchecked.
require "test_helper"
require "open3"
class LateArguments < Minitest::Test
  def test_replaced_where
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/installer.rb"
      Probe.write(root, path, <<~SRC)
        class Installer
          def self.run
            Order.define_singleton_method(:where) { |token:| token }
          end
          def self.valid = Order.where(token: 7)
          def self.invalid = Order.where
          def self.control = Comment.where(not_a_column: 7)
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        Installer.run
        abort unless Installer.valid == 7
        begin
          Installer.invalid
          abort "accepted with no keywords"
        rescue ArgumentError => e
          abort unless e.message.include?("token")
        end
      SRC
      _, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      status, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report.lines.grep(/installer/).map { _1[0,160] }
      puts File.read(File.join(root, "sig/sigfactory/order.rbs")).lines.grep(/def self.where:/)
      assert_equal 1, status, report + log
      assert report.include?("#{path}:7:"), report
      refute report.include?("#{path}:5:"), report
    end
  end
end
