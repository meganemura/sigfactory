# frozen_string_literal: true

# Synthetic controller methods only. No application boot or network.
require_relative "format_output"
require "action_controller"
require "action_dispatch/testing/test_request"
require "tmpdir"
require "fileutils"

def run_action(klass, mime)
  controller = klass.new
  request = ActionDispatch::TestRequest.create
  request.set_header("HTTP_ACCEPT", mime)
  controller.set_request!(request)
  controller.set_response!(ActionDispatch::Response.new)
  value = controller.index
  return 0 if value.nil?
  return 1 if value.is_a?(String)
  raise "unexpected value"
rescue ActionController::UnknownFormat
  nil
end

def action(body)
  "def index; respond_to { |f| #{body} }; end"
end

lines = ["import FormatOutput", "open Sigfactory.FormatSelection Sigfactory.FormatOutput"]
counts = Hash.new(0)
choices = %w[html json any].product(["", ' { "ok" }', " { nil }"]).map { |name, suffix| "f.#{name}#{suffix}" }
choices.repeated_permutation(2) do |pair|
  text = action(pair.join("; "))
  root = FormatOutput.parse(text)
  registrations = FormatOutput.extract(root) or raise text
  tags = FormatOutput.infer(root) or raise text
  arms = "[#{registrations.map { |k,t| "(#{k},#{t})" }.join(', ')}]"
  lines << "#guard accepts #{arms} #{tags.inspect}"
  klass = Class.new(ActionController::Base)
  klass.class_eval(text)
  {"text/html" => 1, "application/json" => 2}.each do |mime, key|
    tag = run_action(klass, mime)
    counts[tag.nil? ? :unknown_format : :normal] += 1
    raise text if tag && !tags.include?(tag)
    lines << "#guard select #{arms} #{key} == #{tag.nil? ? 'none' : "some #{tag}"}"
  end
end
['f.instance_exec { html { 42 }; "x" }', 'f.html { f.json; "x" }', 'f.html { |v| "x" }',
 'f = other; f.html', 'f.html.phone', 'f.any(:html)', 'f.json(&handler)', 'f.html if flag',
 'f.html { "#{call}" }', 'other; f.html'].each do |body|
  raise body if FormatOutput.extract(FormatOutput.parse(action(body)))
end
lines << "#guard !accepts [(1,0),(2,1)] [1]"
lines << "#guard !accepts [(1,0),(2,1)] [0]"
Dir.mktmpdir do |dir|
  %w[FormatSelection FormatOutput].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "Action Pack #{ActionPack.version} #{counts.inspect}"
