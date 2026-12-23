require "test_helper"
require "open3"

class KeyBody < Minitest::Test
  def test_rest
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/key_reader.rb"
      Probe.write(root, path, <<~SRC)
        class KeyReader
          def read(**rest) = rest.keys.fetch(0).id2name
          def literal = read(**{"x" => 1})
          def control = read(**{x: 1})
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        reader = KeyReader.new
        abort unless reader.control == "x"
        begin
          reader.literal
        rescue NoMethodError => error
          abort unless error.name == :id2name && error.receiver == "x"
          puts "String#id2name"
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal "String#id2name", out.lines.last.strip
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      puts File.read(File.join(root, "sig/sigfactory/key_reader.rbs"))
      assert_equal 1, code, msg + err
      assert_match(/key_reader.rb:[23]:/, msg)
    end
  end
end
