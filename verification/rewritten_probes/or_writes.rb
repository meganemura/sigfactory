# frozen_string_literal: true

# Writes the plain case files of test/probes again with the first write of
# each local of a def as `||=`, which gives the same value there. A guard
# that knows the plain write alone then shows as a wrong type.
# Usage: ruby or_writes.rb CHECKOUT OUT_FOLDER [PARTS]
require "prism"
root, out, parts = ARGV
rows = []
Dir[File.join(root, "test/probes/**/*cases*.rb")].sort.each do |file|
  text = File.read(file)
  next if text.include?("SHOP")
  box = Module.new
  begin
    load(file, box)
    list = box.const_get(:CASES, false)
  rescue Exception => e
    warn "#{file}: #{e.class}"; next
  end
  list.each do |name, source, run, target|
    next unless source.is_a?(String)
    parsed = Prism.parse(source); next unless parsed.success?
    edits = []
    visit = lambda do |node|
      if node.is_a?(Prism::DefNode)
        seen = {}
        Array(node.parameters&.compact_child_nodes).each { |p| seen[p.name] = true if p.respond_to?(:name) }
        walk = lambda do |n, top|
          return if n.is_a?(Prism::DefNode) && !n.equal?(node)
          if n.is_a?(Prism::LocalVariableWriteNode)
            edits << n.operator_loc.start_offset if top && !seen[n.name]
            seen[n.name] = true
            walk.(n.value, false)
          else
            seen[n.name] = true if n.class.name.include?("LocalVariable") && n.respond_to?(:name)
            inner = top && [Prism::DefNode, Prism::StatementsNode].any? { n.is_a?(_1) }
            n.compact_child_nodes.each { walk.(_1, inner) }
          end
        end
        walk.(node, true)
      end
      node.compact_child_nodes.each(&visit)
    end
    visit.(parsed.value)
    next if edits.empty?
    made = source.b
    edits.uniq.sort.reverse_each { made.insert(_1, "||") }
    made.force_encoding(source.encoding)
    next unless Prism.parse(made).success?
    rows << ["#{file.delete_prefix(root).delete_prefix("/test/probes/")}: #{name}", made, run, target]
  end
end
warn "#{rows.size} rows"
rows.each_slice((rows.size / (parts || 6).to_f).ceil).with_index { |part, at| File.write("#{out}/c#{at}_cases.rb", "CASES = Marshal.load(File.binread(#{"#{out}/c#{at}.bin".dump}))\n"); File.binwrite("#{out}/c#{at}.bin", Marshal.dump(part)) }
