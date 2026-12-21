# frozen_string_literal: true

require "prism"

# Pass target directories. Count syntax only, including nested ensure clauses.
abort "pass target directories" if ARGV.empty?
ARGV.each do |root|
  files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
  abort "missing target #{root}" if files.empty?
  counts = Hash.new(0)
  files.each do |file|
    parsed = Prism.parse_file(file)
    abort "parse failed #{file}" unless parsed.success?
    parsed.value.breadth_first_search do |node|
      if node.is_a?(Prism::EnsureNode)
        body = node.statements&.body || []
        call = body.first
        kind = if body.size != 1 || !call.is_a?(Prism::CallNode)
                 :other
               elsif call.safe_navigation? && call.receiver.is_a?(Prism::LocalVariableReadNode) &&
                     call.name == :close && !call.arguments && !call.block
                 :local_safe_close
               else
                 :other_call
               end
        counts[kind] += 1
      end
      false
    end
  end
  puts [File.basename(root), files.size, counts.values.sum, counts].inspect
end
