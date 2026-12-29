# frozen_string_literal: true

require_relative "reach"

module Chain
  # Investigate missing connectivity. Extra edges record mentions,
  # not value flow. No graph answer ever depends on these edges.
  class Context < Source
    def mentions(mode)
      links = Hash.new { |h, k| h[k] = Set.new }
      by_name = defs.keys.reject { _1.last == "initialize" }.group_by(&:last)
      defs.each do |key, nodes|
        next unless nodes.one?
        body = nodes.first.body
        next unless body
        node = mode == :tail && body.is_a?(Prism::StatementsNode) ? body.body.last : body
        target = method_id(key)
        ResponseRoute.nodes(node).each do |part|
          case part
          when Prism::LocalVariableReadNode
            id = parameter_id(key, part.name)
            links[target] << id if parameters.fetch(key, []).include?(id)
          when Prism::InstanceVariableReadNode
            links[target] << field(key, part.name) unless key[1]
          when Prism::CallNode
            dest = origin(part, key)
            if dest && defs.key?(dest) && dest.last != "initialize"
              links[target] << method_id(dest)
            elsif mode == :names
              by_name.fetch(part.name.to_s, []).each { links[target] << method_id(_1) }
            end
          end
        end
      end
      links
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    scan = Chain::Context.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    graph = scan.build
    %i[tail body names].each do |mode|
      p mode => Chain::Reach.new(graph, extra: scan.mentions(mode)).measure.except(:by_kind)
    end
  end
end
