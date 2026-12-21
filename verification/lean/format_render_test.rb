# frozen_string_literal: true

# Standalone process, synthetic controller only.
require "action_controller"
require "action_dispatch/testing/test_request"
require "tmpdir"
require "fileutils"

Dir.mktmpdir do |dir|
  files = %w[FormatSelection FormatRender FormatJson FormatEncoder EncoderReuse ../contracts/gems/actionpack/controller_renders/ControllerRenders]
  files.each { FileUtils.cp(File.expand_path("#{_1}.lean", __dir__), dir) }
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "EncoderReuse.lean"))
end

ActionController::Renderers.add(:verify_probe) { |obj, _opts| obj }
begin
  klass = Class.new(ActionController::Base) do
    def index
      respond_to do |f|
        f.html { render plain: "ok" }
        f.json { render verify_probe: ["ok"] }
      end
    end
  end
  {"text/html" => String, "application/json" => Array}.each do |mime, expected|
    controller = klass.new
    request = ActionDispatch::TestRequest.create
    request.set_header("HTTP_ACCEPT", mime)
    controller.set_request!(request)
    controller.set_response!(ActionDispatch::Response.new)
    raise mime unless controller.index.is_a?(expected)
  end
  puts "Action Pack #{ActionPack.version}: plain String, custom Array"
ensure
  ActionController::Renderers.remove(:verify_probe)
end

class JsonProbeController < ActionController::Base
  def index(value)
    respond_to { |f| f.json { render json: value } }
  end
end

direct = String.new("ok")
def direct.to_json(*) = raise("unexpected encoding")
custom = Object.new
def custom.to_json(*) = ["ok"]
[[direct, String], [{ok: true}, String], [custom, Array]].each do |value, expected|
  controller = JsonProbeController.new
  request = ActionDispatch::TestRequest.create
  request.set_header("HTTP_ACCEPT", "application/json")
  controller.set_request!(request)
  controller.set_response!(ActionDispatch::Response.new)
  raise expected.name unless controller.index(value).is_a?(expected)
end
puts "JSON bypass, Hash encoding and custom Array checked"

# Process-local writer and cache probe. Never boot an application.
encoding = ActiveSupport::JSON::Encoding
original = encoding.json_encoder
raise "unexpected encoder" unless original == encoding::JSONGemCoderEncoder
nested = Object.new
def nested.as_json(*) = ["<&>"]
payload = {nested: nested}
options = [{}, {escape: false}, {escape: true}]
options.each { |opts| raise unless payload.to_json(opts).is_a?(String) }

probe = Class.new do
  def initialize(*) = nil
  def encode(*) = ["custom"]
end
partial = Class.new do
  def initialize(opts = {})
    raise ArgumentError, "second cache" if opts == {escape: false}
  end
  def encode(*) = "new"
end
begin
  encoding.json_encoder = probe
  raise unless options.all? { |opts| payload.to_json(opts).is_a?(Array) }
  begin
    encoding.json_encoder = partial
    raise "expected construction failure"
  rescue ArgumentError => e
    raise unless e.message == "second cache"
  end
  raise unless encoding.json_encoder == partial
  raise unless options.map { |opts| payload.to_json(opts).class } == [String, Array, String]
ensure
  encoding.json_encoder = original
end
puts "Three encoder routes and partial cache replacement checked"
