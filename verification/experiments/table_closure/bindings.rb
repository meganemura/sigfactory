# frozen_string_literal: true

require_relative "rename"

# Compare two checker runs over identical test texts. The only intended
# changes are in the API signatures. A surviving call can silently select
# a different declaration when a method inherits its old name.
module Bindings
  module_function

  def index(files)
    sites = Hash.new { |h, k| h[k] = [] }
    files.each do |file|
      next unless file["status"] == "typed"
      file.fetch("calls", []).each do |call|
        sites[[file.fetch("path"), call.fetch("start"), call.fetch("end"), call.fetch("method_name")]] << call
      end
    end
    sites
  end

  def compare(before, after, renamed)
    raise "Unequal file sets" unless before.map { _1.fetch("path") }.sort == after.map { _1.fetch("path") }.sort
    left, right = index(before), index(after)
    left.filter_map do |key, calls|
      next unless calls.any? { |call| call["kind"] == "typed" && (Array(call["method_decls"]) & renamed.to_a).any? }
      old = calls.first
      fresh = right.fetch(key, [])
      outcome = if !calls.one? || !fresh.one? || !old["method_decls"].one?
                  :unresolved
                elsif fresh.first["kind"] == "no_method"
                  :missing
                elsif fresh.first["kind"] != "typed" || !fresh.first["method_decls"]&.one?
                  :unresolved
                elsif fresh.first["method_decls"] == old["method_decls"]
                  :same
                elsif fresh.first["receiver_type"] == old["receiver_type"]
                  :different_declaration
                else
                  :different_receiver
                end
      [key, outcome]
    end.to_h
  end
end

if $PROGRAM_NAME == __FILE__
  project, *logs = ARGV
  before, control, changed = logs.map { JSON.parse(File.read(_1)).fetch("files") }
  selected = TestPairs.candidates(project, before)
  plans = Dir.chdir(project) { Rename.plans(selected.keys.to_set) }
  renamed = plans.flat_map { _1.fetch(:keys) }.map { |owner, name| "::#{owner}##{name}" }.to_set
  raise "No selected signatures" if renamed.empty?
  [control, changed].each do |rows|
    outcomes = Bindings.compare(before, rows, renamed)
    puts "compared #{outcomes.size}, outcomes #{outcomes.values.tally}"
  end
end
