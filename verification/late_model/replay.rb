# frozen_string_literal: true

# Run with bundle exec ruby -Itest /path/to/replay.rb from the target checkout.
require "test_helper"
require "open3"
require "rbs"

class ModelAfter < Minitest::Test
  def test_late
    verify(false)
  end

  def test_alias_only
    verify(true)
  end

  def verify(alias_only)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      body = <<~SRC
        class Installer
          def self.run
            Order.define_singleton_method(:where) { |*args| 7 }
            Order.class_eval do
              def note = 7
              def customer = 7
              def pending? = 7
            end
          end
        end
      SRC
      body = "class Installer; def self.run; Order.class_eval { def remark = 7 }; end; end" if alias_only
      Probe.write(root, "app/models/installer.rb", body)
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        Installer.run
        o = Order.new
        abort unless #{alias_only ? "o.remark == 7 && o.note.nil?" : "[Order.where, o.note, o.customer, o.pending?] == [7] * 4"}
      SRC
      _, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      text = File.read(File.join(root,"sig/sigfactory/order.rbs"))
      members = RBS::Parser.parse_signature(text).last.first(3).flat_map(&:members)
      methods = members.grep(RBS::AST::Members::MethodDefinition)
      types = lambda do |name, kind = :instance|
        method = methods.find { _1.kind == kind && _1.name == name }
        method&.overloads&.map { _1.method_type.type.return_type.to_s }&.uniq
      end
      if alias_only
        assert_equal ["::String?"], types.call(:note)
        refute text.match?(/alias remark note\b/)
        assert_equal ["untyped"], types.call(:remark)
      else
        found = %i[note customer pending?].to_h { [_1, types.call(_1)] }
        found[:where] = types.call(:where, :singleton)
        assert_equal ["::ActiveSupport::TimeWithZone?"], types.call(:placed_at)
        assert_equal found.transform_values { ["untyped"] }, found
      end
    end
  end
end
