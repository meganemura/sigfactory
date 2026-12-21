# frozen_string_literal: true

# Standalone process, synthetic controller only.
require "action_controller"
require "action_dispatch/testing/test_request"
require "tmpdir"
require "fileutils"

Dir.mktmpdir do |dir|
  files = %w[FormatSelection FormatRender ../contracts/gems/actionpack/controller_renders/ControllerRenders]
  files.each { FileUtils.cp(File.expand_path("#{_1}.lean", __dir__), dir) }
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "FormatRender.lean"))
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
