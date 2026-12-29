# frozen_string_literal: true

require_relative "receiver_budget"

module Chain
  class InnerContracts < ReceiverBudget
    def receiver_request(recv, key, name)
      slot, = super
      dest = if !slot && recv.is_a?(Prism::CallNode) && !recv.block &&
                !recv.safe_navigation? && !recv.attribute_write?
               origin(recv, key)
             end
      dest = nil if dest && (dest.last == "initialize" || defs.key?(dest))
      [slot, name, recv&.type, dest]
    end

    def connect(graph, extra, demands, modules)
      demands.each_value do |calls|
        calls.each do |request|
          dest = request[3]
          next unless dest
          _, owner, info = FieldLookup.first(modules, dest)
          next unless owner && info[2] == owner.last
          token = "external:" + JSON.generate([owner, nil])
          request[0] = token
          request[3] = extra.include?(token) ? :existing : :additional
          graph.add(token, :contract, stop: :outside) unless graph.rows.key?(token)
        end
      end
      extra.merge(graph.rows.keys.grep(/^external:/))
    end

    def self.restrict(runs, modes)
      runs.map do |g, missing, ids, extra, demands|
        filtered = demands.transform_values do |calls|
          calls.map do |slot, name, kind, mode|
            [modes.include?(mode) ? nil : slot, name, kind]
          end
        end
        [g, missing, ids, extra, filtered]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::InnerContracts.extract(*_1) }
  refs = ARGV.each_slice(2).map { |_, project| inventory(project) }
  [[:existing, :additional], [:additional], []].each do |skip|
    p excluded: skip
    Chain::ReceiverBudget.report(Chain::InnerContracts.restrict(runs, skip), refs)
  end
end
