# frozen_string_literal: true

require "action_controller"
require "action_controller/test_case"
require "tmpdir"
require "fileutils"

class SelfReceiverController < ActionController::Base
  attr_reader :writes

  def index(other, mode)
    @writes = []
    history = @writes
    respond_to do |f|
      f.html do
        @mark = :html
        history << self
        raise "after write" if mode == :raise
      end
      f.json { @mark = :json; history << self }
      if mode == :transfer
        f.format = Mime[:html]
        other.singleton_class.define_method(:play, f.response)
        other.play
      end
    end
  end
end

lines = ["import ResponseSelf", "open Sigfactory.ResponseSelf"]
%i[normal raise transfer].product(%i[html json]).each do |mode, format|
  c = SelfReceiverController.new
  request = ActionController::TestRequest.create(SelfReceiverController)
  request.set_header("HTTP_ACCEPT", Mime[format].to_s)
  c.set_request!(request)
  c.set_response! ActionDispatch::TestResponse.new
  other = Object.new
  raised = false
  begin
    c.index(other, mode)
  rescue RuntimeError => e
    raise unless e.message == "after write"
    raised = true
  end
  raise unless raised == (mode == :raise && format == :html)
  raise unless c.instance_variable_get(:@mark) == format
  raise unless other.instance_variable_defined?(:@mark) == (mode == :transfer)
  trace = c.writes.map { |receiver| receiver.equal?(c) ? 1 : receiver.equal?(other) ? 2 : raise }
  events = "[Event.register 1, .register 2#{', .expose 2' if mode == :transfer}]"
  key = format == :html ? 1 : 2
  lines << "#guard closed #{events} == #{mode != :transfer}"
  lines << "#guard finish (#{events}.foldl (step 1) ⟨[], []⟩) #{key} == #{trace.inspect}"
end

Dir.mktmpdir do |dir|
  %w[FormatSelection ResponseSelf].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "six Rails receiver traces matched"
