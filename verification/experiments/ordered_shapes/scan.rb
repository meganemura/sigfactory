# frozen_string_literal: true

require_relative "shape"

# Placeholder tags record a dependency on a parameter, not a type fact.
counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |file|
  parsed = Prism.parse_file(file)
  raise unless parsed.success?

  counts[:files] += 1
  queue = [parsed.value]
  queue.each do |node|
    queue.concat(node.compact_child_nodes)
    next unless Prism::DefNode === node && Prism::StatementsNode === node.body
    next unless node.body.body.one?

    body = node.body.body.first
    next unless Prism::ArrayNode === body || Prism::HashNode === body

    kind = Prism::ArrayNode === body ? :array : :hash
    counts[[kind, :single]] += 1
    model = Shape.new(body)
    if model.predict({})
      counts[[kind, :closed]] += 1
      next
    end

    parameters = node.parameters&.requireds.to_a.grep(Prism::RequiredParameterNode)
    tags = parameters.to_h { |parameter| [parameter.name, :input] }
    if model.predict(tags)
      counts[[kind, :needs_input]] += 1
    else
      descendants = [body]
      descendants.each { |child| descendants.concat(child.compact_child_nodes) }
      descendants.grep(Prism::CallNode).each do |call|
        receiver = call.receiver
        next unless receiver.nil? || (Prism::LocalVariableReadNode === receiver && tags.key?(receiver.name))

        tags[[receiver&.name, call.name]] = :call_result
      end
      counts[[kind, model.predict(tags) ? :needs_calls : :outside]] += 1
    end
  end
end
counts.each { |k, n| p [k, n] }
