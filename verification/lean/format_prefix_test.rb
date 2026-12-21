# frozen_string_literal: true

# A synthetic RHS changes singleton dispatch. This is not a Rails
# application test and does not modify global classes.
require_relative "format_output"
require "action_controller"
require "action_dispatch/testing/test_request"
require "tmpdir"
require "fileutils"

source = 'def index; @x = prepare; respond_to { |f| f.html { "ok" } }; end'
root = FormatOutput.parse(source)
raise unless FormatOutput.infer(root) == [1]
klass = Class.new(ActionController::Base) do
  attr_accessor :replace
  def prepare
    define_singleton_method(:respond_to) { 42 } if replace
    1
  end
end
klass.class_eval(source)
[false, true].each do |replace|
  c = klass.new
  c.replace = replace
  request = ActionDispatch::TestRequest.create
  request.set_header("HTTP_ACCEPT", "text/html")
  c.set_request!(request)
  c.set_response!(ActionDispatch::Response.new)
  before = c.method(:respond_to)
  result = c.index
  raise unless result == (replace ? 42 : "ok")
  raise unless (before != c.method(:respond_to)) == replace
end
Dir.mktmpdir do |dir|
  %w[CoreRuby FormatSelection FormatOutput FormatPrefix].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "FormatPrefix.lean"))
end
