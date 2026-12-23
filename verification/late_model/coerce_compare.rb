require "test_helper"
require "open3"

class CoercionBoundary < Minitest::Test
  def test_integer_plus
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/implicit_box.rb"
      Probe.write(root, path, <<~SRC)
        class ImplicitBox
          def sum = 1 + self
          private def coerce(x) = [x, 2]
        end
        class OpenBox
          def sum = 1 + self
          def coerce(x) = [x, 2]
        end
        class MissingBox
          def sum = 1 + self
        end
        class InvalidBox
          def sum = 1 + self
          def coerce(x) = [x]
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        p [ImplicitBox, OpenBox, MissingBox, InvalidBox].map { |klass|
          begin
            klass.new.sum
          rescue TypeError
            :type_error
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [3, 3, :type_error, :type_error].inspect, out.lines.last.strip
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      assert_equal 1, code, msg + err
      lines = msg.scan(/implicit_box\.rb:(\d+):.*Cannot find compatible overloading/).flatten.map(&:to_i).uniq.sort
      assert_equal [10, 13], lines
    end
  end
end
