# frozen_string_literal: true

require_relative "audit"

# Find direct test uses of a named app method. Keep a private manifest
# so a missing diagnostic can be traced to the exact original call.
module TestPairs
  module_function

  def uses(files)
    by_name = Hash.new { |h, k| h[k] = [] }
    files.each do |file|
      path = file.fetch("path")
      next unless path.match?(%r{\A(test|spec)/}) && file["status"] == "typed"

      file.fetch("calls").each do |call|
        next unless call["kind"] == "typed" && call["receiver"]
        receiver = call["receiver_type"]
        name = call["method_name"]
        next unless receiver&.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        next unless name&.match?(/\A[a-z_]\w*[?!]?\z/)
        next unless call["method_decls"] == ["#{receiver}##{name}"]
        next unless call.dig("start", "line") == call.dig("end", "line")

        by_name[[receiver.delete_prefix("::"), name]] << [path, call.dig("start", "line")]
      end
    end
    by_name
  end

  def candidates(root, files)
    audit = BodyAudit.new(root)
    uses(files).select { |(owner, name), _| audit.status(owner, name) == :matched }
  end
end

if $PROGRAM_NAME == __FILE__
  root, log = ARGV
  rows = TestPairs.candidates(root, JSON.parse(File.read(log)).fetch("files"))
  puts "#{rows.size} distinct app methods, #{rows.values.sum(&:size)} uses, #{rows.values.flatten(1).uniq.size} lines"
end
