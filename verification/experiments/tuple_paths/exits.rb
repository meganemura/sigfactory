# frozen_string_literal: true

require "prism"

# Enumerate explicit returns and the final expression. This is a syntax
# audit, not a control-flow proof or a resolution of dynamic dispatch.
targets = { "cli" => %i[write_signatures readers guarded_code prepare guard_notes],
            "guards" => [:notes], "unsaved" => [:notes] }
targets.each do |part, names|
  tree = Prism.parse_file("lib/sigfactory/#{part}.rb")
  raise unless tree.success?

  queue = [tree.value]
  queue.each do |node|
    queue.concat(node.compact_child_nodes)
    next unless Prism::DefNode === node && names.include?(node.name)

    body = node.body
    raise unless Prism::StatementsNode === body

    last = body.body.last
    tail = Prism::CallNode === last ? [last.receiver&.slice&.split("(")&.first, last.name].join(".") : last.type
    returns = []
    children = [body]
    children.each do |child|
      next if Prism::DefNode === child || Prism::LambdaNode === child

      children.concat(child.compact_child_nodes)
      next unless Prism::ReturnNode === child

      returns << (child.arguments&.arguments || []).map(&:type)
    end
    kind = node.receiver ? "." : "#"
    puts "#{part}#{kind}#{node.name} tail #{tail} explicit #{returns.inspect}"
  end
end
