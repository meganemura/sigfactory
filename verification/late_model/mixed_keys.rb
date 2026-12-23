require "test_helper"
require "open3"

class MixedKeys < Minitest::Test
  def test_keyword_rest
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/key_reader.rb"
      Probe.write(root, path, <<~SRC)
        class KeyReader
          def read(full: true, **rest) = [full, rest]
          def mixed = read(**{"full" => true}.merge(full: false))
          def control = read(**{other: true}.merge(full: false))
        end
      SRC
      script = 'require "./config/environment"; r = KeyReader.new; puts([r.mixed, r.control] == [[false, {"full" => true}], [false, {other: true}]])'
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal "true", out.lines.last.strip
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      puts File.read(File.join(root, "sig/sigfactory/key_reader.rbs"))
      assert_equal 0, code, msg + err
    end
  end
end
