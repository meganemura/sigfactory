# frozen_string_literal: true

# Standalone process, synthetic controller only.
require "action_controller"
require "action_dispatch/testing/test_request"
require "tmpdir"
require "fileutils"

Dir.mktmpdir do |dir|
  files = %w[FormatSelection FormatRender FormatJson RenderExit RenderBuffer ../contracts/gems/actionpack/controller_renders/ControllerRenders]
  files.each { FileUtils.cp(File.expand_path("#{_1}.lean", __dir__), dir) }
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "RenderBuffer.lean"))
end

require "action_view"
require "action_controller/test_case"
require_relative "../../lib/sigfactory/reflect"

class BufferController < ActionController::Base
  helper Module.new {
    def temporary(fail_now)
      saved = @output_buffer
      @output_buffer = ["x"]
      raise "stop" if fail_now
      @output_buffer = saved
    end

    def restored
      saved = @output_buffer
      temporary(true)
    ensure
      @output_buffer = saved
    end
  }
end

Dir.mktmpdir do |dir|
  BufferController.prepend_view_path(dir)
  parser = ActionView::Resolver::PathParser.new
  { "temporary(false)" => String, "temporary(true)" => Array, "restored" => String }.each_with_index do |(call, type), i|
    name = "sample#{i}.html.erb"
    file = File.join(dir, name)
    File.write(file, "<% begin; #{call}; rescue RuntimeError; end %>")
    raise unless Sigfactory::Reflect::PlainTemplates.plain?(file, parser.parse(name), :erb)
    c = BufferController.new
    c.set_request! ActionController::TestRequest.create(BufferController)
    c.set_response! ActionDispatch::TestResponse.new
    value = c.render(template: "sample#{i}", layout: false)
    raise "expected #{type}, got #{value.class}" unless type === value
  end
end
puts "normal restore, rescued error and ensure checked"
