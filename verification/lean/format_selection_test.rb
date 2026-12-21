# frozen_string_literal: true

# Exercise the actual Collector with a fixed negotiated format. This
# isolates response lookup from request negotiation and controller hooks.
require "action_controller"
require "tmpdir"
require "fileutils"

collector = ActionController::MimeResponds::Collector
lines = ["import FormatSelection", "open Sigfactory.FormatSelection"]
selectors = %i[any html json]
choices = selectors.product([0, 1, 2])
counts = Hash.new(0)
choices.repeated_permutation(2) do |arms|
  %i[html json].each do |key|
    c = collector.new([], [])
    arms.each do |name, tag|
      if tag.zero?
        c.public_send(name)
      else
        c.public_send(name) { tag }
      end
    end
    encoded = arms.map { |name, tag| "(#{selectors.index(name)}, #{tag})" }
    unless arms.any? { |name, _| name == key || name == :any }
      lines << "#guard select [#{encoded.join(', ')}] #{selectors.index(key)} == none"
      counts[:unsupported] += 1
      next
    end
    c.format = Mime[key]
    handler = c.response
    raise if handler && handler.arity != 0
    value = handler&.call
    counts[value.nil? ? :bare : :called] += 1
    lines << "#guard select [#{encoded.join(', ')}] #{selectors.index(key)} == some #{value || 0}"
  end
end

# An arbitrary send can install a response unrelated to its own result.
c = collector.new([], [])
outer = c.instance_exec { html { 42 }; "x" }
c.format = Mime[:html]
raise unless outer == "x" && c.response.call == 42

Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "FormatSelection.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "Action Pack #{ActionPack.version}: #{counts.inspect}"
