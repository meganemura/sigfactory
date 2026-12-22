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

  MODULE_CASES = {
    control: "nil",
    prepend: "res.singleton_class.prepend(OddHeaders)",
    extend: "res.extend(OddHeaders)",
    restore: "nil"
  }.freeze

  WRAPPED_CASES = MODULE_CASES.except(:restore).merge(
    grouped: "res.singleton_class.prepend((OddHeaders))",
    splat: "res.extend(*[OddHeaders])",
    restore: "nil"
  ).freeze

  def with_shop
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      app = File.join(root, "config/application.rb")
      anchor = 'require "action_mailer/railtie"'
      File.write(app, File.read(app).sub(anchor) { "require \"action_controller/railtie\"\n" + anchor })
      yield root
    end
  end

  def test_single_response_override
    with_shop do |root|
      trees = {}
      cases = { nil => CASES, "0" => CASES, "1" => MODULE_CASES, "wrapped" => WRAPPED_CASES }.fetch(ENV["RESPONSE_MODULES"])
      modules = !cases.equal?(CASES)
      if modules
        File.open(File.join(root, Sigfactory::Init::CONFIG), "a") { |f| f.puts "\nSigfactory.types_from_bodies = true" }
        Probe.write(root, "app/models/odd_headers.rb", "module OddHeaders\n  def headers = 7\nend\n")
      end
      types = cases.map do |kind, change|
        Probe.write(root, "app/models/response_pair.rb", <<~SRC)
          class ResponsePair
            def read
              res = ActionDispatch::Response.new
              other = ActionDispatch::Response.new
              #{change}
              #{modules ? "res.headers" : "[res.headers, other.headers]"}
            end
          end
        SRC
        command = <<~RUBY
          require_relative "config/environment"
          Rails.application.eager_load!
          result = ResponsePair.new.read
          puts result.is_a?(Array) ? result.map { |x| x.class.name }.join(",") : result.class.name
        RUBY
        out, err, status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", command, chdir: root) }
        assert status.success?, err
        expected = change == "nil" ? "Rack::Headers,Rack::Headers" : "Integer,Rack::Headers"
        expected = expected.split(',').first if modules
        assert_equal expected, out.lines.last.strip
        dir = generate(root, trees, kind)
        type = reader_type(dir, "action_dispatch/response", "ActionDispatch::Response", :headers)
        pair = [type]
        pair << reader_type(dir, "response_pair", "ResponsePair", :read) if modules
        p [kind, expected, pair]
        pair
      end
      assert_empty (trees[:control].keys | trees[:restore].keys).reject { |k| trees[:control][k] == trees[:restore][k] }
      claims = cases.keys.zip(types).to_h.except(:control, :restore)
      assert_empty claims.reject { |_, pair| pair.all? { |t| t == "untyped" } }, "one instance can violate the class contract"
      assert_equal ["::Rack::Headers"] * 2, [types.first.first, types.last.first], "control coverage changed"
    end
  end

  def test_request_relay
    with_shop do |root|
      File.open(File.join(root, Sigfactory::Init::CONFIG), "a") { |f| f.puts "\nSigfactory.types_from_bodies = true" }
      trees = {}
      types = %i[plain direct forward positional restored].map do |mode|
        handler = case mode
                  when :forward then "def method_missing(n,*a) = target.public_send(n,*a)"
                  when :positional then "def method_missing(n,v) = target.public_send(n,v)"
                  else "attr_accessor :request"
                  end
        Probe.write(root, "app/models/relay.rb", <<~SRC)
          class Relay
            class << self
              attr_accessor :target
              #{handler}
            end
          end
        SRC
        Probe.write(root, "app/controllers/boxes_controller.rb", <<~SRC)
          class BoxesController < ActionController::Base
            def read_request = request
            def run
              Relay.target = self
              #{mode == :direct ? "self" : "Relay"}.request = 7
              read_request
            end
          end
        SRC
        command = <<~RUBY
          require_relative "config/environment"
          Rails.application.eager_load!
          controller = BoxesController.new
          controller.set_request!(ActionDispatch::Request.new({}))
          puts controller.run.class
        RUBY
        out, err, status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", command, chdir: root) }
        assert status.success?, err
        expected = %i[direct forward positional].include?(mode) ? "Integer" : "ActionDispatch::Request"
        assert_equal expected, out.lines.last.strip
        dir = generate(root, trees, mode)
        pair = [reader_type(dir, "action_controller/metal", "ActionController::Metal", :request),
                reader_type(dir, "boxes_controller", "BoxesController", :read_request)]
        p [mode, expected, pair]
        pair
      end
      assert_empty (trees[:plain].keys | trees[:restored].keys).reject { |k| trees[:plain][k] == trees[:restored][k] }
      assert_equal ["untyped"] * 2, types[1], "direct assignment"
      assert_equal ["untyped"] * 2, types[2], "forwarded assignment"
      assert_equal ["untyped"] * 2, types[3], "single positional argument"
      assert_equal ["::ActionDispatch::Request"] * 2, types.first, "control coverage changed"
    end
  end

  def generate(root, trees, kind)
    code, msg, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, code, msg + err
    dir = File.join(root, "sig/sigfactory")
    paths = Dir.glob("**/*.rbs", base: dir).sort
    trees[kind] = paths.to_h { |path| [path, Digest::SHA256.file(File.join(dir, path)).hexdigest] }
    if (dest = ENV["READER_MANIFEST_DIR"])
      File.open(File.join(dest, "#{kind}.json"), "wx") { |file| file.puts JSON.generate(trees[kind]) }
    end
    dir
  end

  def reader_type(dir, file, owner, name)
    path = File.join(dir, "#{file}.rbs")
    declarations = RBS::Parser.parse_signature(File.read(path)).last
    owners = declarations.select { |d| d.name.to_s.delete_prefix("::") == owner }
    assert_equal 1, owners.size
    methods = owners.first.members.grep(RBS::AST::Members::MethodDefinition)
    readers = methods.select { |m| m.kind == :instance && m.name == name }
    assert_equal 1, readers.size
    assert_equal 1, readers.first.overloads.size
    readers.first.overloads.first.method_type.type.return_type.to_s
  end
end
