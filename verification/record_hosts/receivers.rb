# frozen_string_literal: true

# Run from the checkout under test with bundle exec ruby -Itest PATH.
require "test_helper"
require "open3"
require "rbs"

class MixerReceiversTest < Minitest::Test
  %w[Coupon GiftCoupon].product(%w[extend attach]).each do |target, operation|
    define_method("test_#{target}_#{operation}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        Probe.write(root, "app/models/installer.rb", <<~SRC)
          class Installer
            module LocalCount
              def count = "local"
            end
            class << ::Coupon
              alias attach extend
            end
            def self.run = ::#{target}.#{operation}(LocalCount)
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          models = [Coupon, GiftCoupon, Comment]
          abort unless models.all? { |m| m.count.is_a?(Integer) }
          Installer.run
          puts models.map { |m| m.count.class.name }.join(",")
        SRC
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        runtime = [target == "Coupon" ? "String" : "Integer", "String", "Integer"]
        assert_equal runtime.join(","), out.lines.last.strip
        status, msg, log = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, msg + log
        types = %w[coupon gift_coupon comment].map do |model|
          file = File.join(root, "sig/sigfactory/#{model}.rbs")
          decl = RBS::Parser.parse_signature(File.read(file)).last.first
          members = decl.members.grep(RBS::AST::Members::MethodDefinition)
          method = members.find { _1.name == :count && _1.kind == :singleton }
          method.overloads.map { _1.method_type.type.return_type.to_s }.uniq
        end
        p [target, operation, runtime, types]
        observed = runtime.zip(types)
        assert observed.all? { |value, signatures| signatures == ["untyped"] || signatures == ["::#{value}"] },
               "Safety: signature excludes observed value in #{observed.inspect}"
        assert observed.all? { |value, signatures| value != "Integer" || signatures == ["::Integer"] },
               "Precision: unrelated contract withdrawn in #{observed.inspect}"
      end
    end
  end
end
