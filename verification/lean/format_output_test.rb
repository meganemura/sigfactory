# frozen_string_literal: true

# Synthetic controller methods only. No application boot or network.
require_relative "format_output"
require "action_controller"
require "action_dispatch/testing/test_request"
require "tmpdir"
require "fileutils"

def run_action(klass, mime, variant = nil)
  controller = klass.new
  request = ActionDispatch::TestRequest.create
  request.set_header("HTTP_ACCEPT", mime)
  request.variant = variant if variant
  controller.set_request!(request)
  controller.set_response!(ActionDispatch::Response.new)
  keys = request.formats.map { |m| m == Mime::ALL ? 0 : { html: 1, json: 2, xml: 3, rss: 4, svg: 5 }.fetch(m.symbol) }
  raise "empty request" if keys.empty?
  value = controller.index
  return [keys, 0] if value.nil?
  return [keys, 1] if value.is_a?(String)
  raise "unexpected value"
rescue ActionController::UnknownFormat
  [keys, nil]
end

def action(body)
  "def index; respond_to { |f| #{body} }; end"
end

lines = ["import FormatNegotiation", "open Sigfactory.FormatSelection Sigfactory.FormatOutput"]
counts = Hash.new(0)
registrars = FormatOutput::KEYS.merge(rss: 4, svg: 5)
choices = registrars.keys.product(["", ' { "ok" }', " { nil }"]).map { |name, suffix| "f.#{name}#{suffix}" }
choices.repeated_permutation(2) do |pair|
  text = action(pair.join("; "))
  root = FormatOutput.parse(text)
  registrations = FormatOutput.extract(root, keys: registrars) or raise text
  tags = FormatOutput.infer(root) or raise text
  arms = "[#{registrations.map { |k,t| "(#{k},#{t})" }.join(', ')}]"
  lines << "#guard accepts #{arms} #{tags.inspect}"
  klass = Class.new(ActionController::Base)
  klass.class_eval(text)
  ["text/html", "application/json", "application/xml", "*/*", "application/rss+xml", "image/svg+xml",
   "application/xml, application/json", "application/json, text/html"].each do |mime|
    keys, tag = run_action(klass, mime)
    counts[tag.nil? ? :unknown_format : :normal] += 1
    raise text if tag && !tags.include?(tag)
    lines << "#guard Sigfactory.FormatNegotiation.outcome #{arms} #{keys.inspect} == #{tag.nil? ? 'none' : "some #{tag}"}"
  end
end
['f.instance_exec { html { 42 }; "x" }', 'f.html { f.json; "x" }', 'f.html { |v| "x" }',
 'f = other; f.html', 'f.html.phone', 'f.any(:html)', 'f.json(&handler)', 'f.html if flag',
 'f.html { "#{call}" }', 'other; f.html'].each do |body|
  raise body if FormatOutput.extract(FormatOutput.parse(action(body)))
end
# A nonzero-arity block registers variants. Its own last value is discarded.
variant_source = action('f.html { |v| v.phone { "ok" }; "discarded" }')
raise if FormatOutput.infer(FormatOutput.parse(variant_source))
variant_class = Class.new(ActionController::Base)
variant_class.class_eval(variant_source)
raise unless run_action(variant_class, "text/html") == [[1], 0]
raise unless run_action(variant_class, "text/html", :phone) == [[1], 1]
lines << "#guard !accepts [(1,0),(2,1)] [1]"
lines << "#guard !accepts [(1,0),(2,1)] [0]"
Dir.mktmpdir do |dir|
  %w[FormatSelection FormatOutput FormatNegotiation].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "Action Pack #{ActionPack.version} #{counts.inspect}"
