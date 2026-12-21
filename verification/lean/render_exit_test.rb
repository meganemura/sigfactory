# frozen_string_literal: true

# Standalone process, synthetic controller only.
require "action_controller"
require "action_dispatch/testing/test_request"
require "tmpdir"
require "fileutils"

Dir.mktmpdir do |dir|
  files = %w[FormatSelection FormatRender FormatJson RenderExit ../contracts/gems/actionpack/controller_renders/ControllerRenders]
  files.each { FileUtils.cp(File.expand_path("#{_1}.lean", __dir__), dir) }
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "RenderExit.lean"))
end

require "action_view"
require "action_controller/test_case"

class RenderProbeController < ActionController::Base
  helper Module.new {
    def replace_buffer
      @output_buffer = ["x"]
    end
  }
end

def probe(expected, klass: RenderProbeController, **options)
  c = klass.new
  c.set_request! ActionController::TestRequest.create(klass)
  c.set_response! ActionDispatch::TestResponse.new
  value = c.render(**options)
  raise "expected #{expected}, got #{value.class}" unless expected === value
  raise unless Array === c.response_body
end

external = Object.new
def external.to_json(*) = ["x"]
probe(Array, json: external)
probe(Array, json: external, callback: " ")
probe(String, json: external, callback: "cb")
probe(String, json: { a: 1 })
probe(String, plain: "x")
probe(String, html: "x")
probe(String, body: nil)
broken = Object.new
def broken.as_json(*) = raise(ArgumentError, "encoding failed")
begin
  probe(String, json: broken)
  raise "expected exception"
rescue ArgumentError => e
  raise unless e.message == "encoding failed"
end

class ChangedRenderController < RenderProbeController
  prepend Module.new {
    def render(...)
      super
      [:changed]
    end
  }
end
probe(Array, klass: ChangedRenderController, plain: "x")

Dir.mktmpdir do |dir|
  RenderProbeController.prepend_view_path(dir)
  [
    ["ok", String],
    ["<% replace_buffer %>", Array],
    ['<% @output_buffer = ["x"] %>', Array],
    ['<% [1].each { @output_buffer = ["x"] } %>', Array],
    ['<% begin; ensure; return ["x"]; end %>', Array],
    ['<% return ["x"] %>', Array]
  ].each_with_index do |(body, type), i|
    File.write("#{dir}/example#{i}.html.erb", body)
    probe(type, template: "example#{i}", layout: false)
  end
end
puts "Render exits checked on Action Pack #{ActionPack.version}"
