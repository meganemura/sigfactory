# frozen_string_literal: true

# Standalone process, synthetic controller only.
require "action_controller"
require "action_dispatch/testing/test_request"
require "tmpdir"
require "fileutils"

Dir.mktmpdir do |dir|
  files = %w[FormatSelection FormatRender FormatJson ../contracts/gems/actionpack/controller_renders/ControllerRenders]
  files.each { FileUtils.cp(File.expand_path("#{_1}.lean", __dir__), dir) }
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "FormatJson.lean"))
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
