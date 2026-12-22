# frozen_string_literal: true

require "test_helper"
require "digest"
require "json"
require "open3"
require "rbs"

class ResponsePairReplay < Minitest::Test
  CASES = {
    control: "nil",
    explicit: "def res.headers = 7",
    dynamic: "res.define_singleton_method(:headers) { 7 }",
    restore: "nil"
  }.freeze

  def test_single_response_override
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      app = File.join(root, "config/application.rb")
      anchor = 'require "action_mailer/railtie"'
      File.write(app, File.read(app).sub(anchor) { "require \"action_controller/railtie\"\n" + anchor })
      trees = {}
      types = CASES.map do |kind, change|
        Probe.write(root, "app/models/response_pair.rb", <<~SRC)
          class ResponsePair
            def read
              res = ActionDispatch::Response.new
              other = ActionDispatch::Response.new
              #{change}
              [res.headers, other.headers]
            end
          end
        SRC
        command = <<~RUBY
          require_relative "config/environment"
          Rails.application.eager_load!
          puts ResponsePair.new.read.map { |x| x.class.name }.join(",")
        RUBY
        out, err, status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", command, chdir: root) }
        assert status.success?, err
        expected = change == "nil" ? "Rack::Headers,Rack::Headers" : "Integer,Rack::Headers"
        assert_equal expected, out.lines.last.strip
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        dir = File.join(root, "sig/sigfactory")
        paths = Dir.glob("**/*.rbs", base: dir).sort
        trees[kind] = paths.to_h { |path| [path, Digest::SHA256.file(File.join(dir, path)).hexdigest] }
        if (dest = ENV["READER_MANIFEST_DIR"])
          File.open(File.join(dest, "#{kind}.json"), "wx") { |file| file.puts JSON.generate(trees[kind]) }
        end
        type = headers_type(dir)
        p [kind, expected, type]
        type
      end
      assert_empty (trees[:control].keys | trees[:restore].keys).reject { |k| trees[:control][k] == trees[:restore][k] }
      assert_equal ["untyped", "untyped"], types[1, 2], "one instance can violate the class contract"
      assert_equal ["::Rack::Headers"] * 2, [types.first, types.last], "control coverage changed"
    end
  end

  def headers_type(dir)
    path = File.join(dir, "action_dispatch/response.rbs")
    declarations = RBS::Parser.parse_signature(File.read(path)).last
    owners = declarations.select { |d| d.name.to_s.delete_prefix("::") == "ActionDispatch::Response" }
    assert_equal 1, owners.size
    methods = owners.first.members.grep(RBS::AST::Members::MethodDefinition)
    readers = methods.select { |m| m.kind == :instance && m.name == :headers }
    assert_equal 1, readers.size
    assert_equal 1, readers.first.overloads.size
    readers.first.overloads.first.method_type.type.return_type.to_s
  end
end
