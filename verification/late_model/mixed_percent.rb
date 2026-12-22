# Run with bundle exec ruby -Itest PATH in the target checkout.
require "test_helper"
require "open3"

class MixedPercent < Minitest::Test
  ["coupon.extend(Shouting)", "Coupon.include(Shouting)", "Coupon.prepend(Shouting)",
   "coupon.singleton_class.include(Shouting)", "nil"].each_with_index do |operation, i|
    define_method("test_form_#{i}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        Probe.write(root, "app/models/shouting.rb", <<~'SRC')
          module Shouting
            def percent = "#{super}%"
          end
        SRC
        Probe.write(root, "app/models/presenter.rb", <<~SRC)
          class Presenter
            def self.read(coupon)
              #{operation}
              coupon.percent
            end
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          coupon = Coupon.new(percent: 3)
          abort unless coupon.percent == 3
          p Presenter.read(coupon)
        SRC
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        actual = out.lines.last.strip
        assert_equal operation == "nil" ? "3" : '"3%"', actual
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        row = File.readlines(File.join(root,"sig/sigfactory/coupon.rbs")).grep(/def percent:/).fetch(0)
        p [operation, actual, row.strip]
        assert_equal operation == "nil" ? "::Integer" : "untyped", row.split(" -> ").last.strip
      end
    end
  end
end
