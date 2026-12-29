# frozen_string_literal: true

require_relative "responses"

module Chain
  class Reviews < Responses
    SHARED = %i[wrapper_identity normal_response].freeze
    LOCAL = %i[controller_lookup integer_status].freeze

    # The first options hash has priority over the response options.
    # An unknown first argument may itself be such a hash.
    def self.status(call, non_hash: false)
      args = call.arguments&.arguments || []
      return :arity unless args.size.between?(1, 2)
      args.each_with_index do |arg, i|
        next if i.zero? && non_hash
        return :spread if arg.is_a?(Prism::SplatNode) || arg.is_a?(Prism::ForwardingArgumentsNode)
        next if i.zero? && %i[string_node interpolated_string_node array_node symbol_node integer_node].include?(arg.type)
        unless arg.is_a?(Prism::HashNode) || arg.is_a?(Prism::KeywordHashNode)
          return i.zero? ? :unknown_first : :unknown_second
        end
        keys = {}
        arg.elements.each do |pair|
          return :dynamic unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
          name = pair.key.unescaped
          return :duplicate if keys.key?(name)
          keys[name] = pair.value
        end
        next unless keys.key?("status")
        case keys.fetch("status")
        when Prism::SymbolNode then return :symbol
        when Prism::IntegerNode then return :integer
        else return :custom
        end
      end
      :default
    end

    def route(call, facts)
      first = call.arguments.arguments.first
      name = first.name.to_s
      return :explicit if first.receiver
      return :not_named unless facts.fetch("named_route_helpers").include?(name)
      return :override if facts.fetch("route_overrides").key?(name)
      return :extension unless facts.fetch("route_extensions").empty?
      return :indexed if defs.keys.any? { _1.last == name }
      return :complex if first.block || first.safe_navigation?
      Reviews.status(call, non_hash: true)
    end

    def ledger(current, reference)
      pairs = Set.new
      result = Retain.new(graph, current, reference).measure do |_, derived|
        derived.each_key do |id|
          current.rows.fetch(id).each do |edge|
            edge.requires.each { |name| pairs << [id, name] }
          end
        end
      end
      raise "Invalid ledger" unless result[:feasible] && result[:reviews] == pairs.size
      [result[:decisions], pairs]
    end

    def audit(reference, facts = nil)
      expanded = exits
      before = Recursive.reduce(prune(expanded))
      after = model(expanded, reference)
      old_count, old = ledger(before, reference)
      new_count, current = ledger(after, reference)
      added = current - old
      removed = old - current
      shared = Set.new
      statuses = {}
      unknown = []
      routes = {}
      local = Set.new
      owners = Set.new
      response_ids = current.filter_map { |id, name| id if name == :controller_lookup }.uniq
      response_ids.each do |id|
        expanded.rows.fetch(id).each do |edge|
          call = @calls[edge]
          next unless call && !call.receiver && %i[head redirect_to].include?(call.name)
          SHARED.each { |name| shared << [call.name, name] }
          site = call.location.start_offset
          local << [id, site, :controller_lookup]
          local << [id, site, :integer_status] if call.name == :redirect_to
          statuses[[id, site]] = Reviews.status(call) if call.name == :redirect_to
          if statuses[[id, site]] == :unknown_first
            first = call.arguments.arguments.first
            unknown << if first.is_a?(Prism::CallNode) && first.name.to_s.match?(/_(?:path|url)\z/)
                         routes[[id, site]] = route(call, facts) if facts
                         :route_spelling
                       else
                         first.type
                       end
          end
          owners << [id.split("#").first, call.name]
        end
      end
      untouched = current.count { |_, k| !SHARED.include?(k) && !LOCAL.include?(k) }
      raise "Missing call" unless response_ids.all? { |id| local.any? { |x, _, _| x == id } }
      { routes: routes.values.tally, unknown: unknown.tally, statuses: statuses.values.tally, decisions: [old_count, new_count], added: added.map(&:last).tally, removed: removed.map(&:last).tally,
        rows: response_ids.size, owner_messages: owners.size, sites: local.count { _1.last == :controller_lookup },
        local: local.size, shared: shared.size, untouched: untouched,
        old: old.size, raw: current.size, grouped: untouched + shared.size + local.size }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Reviews.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  facts = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory", "facts.json")))
  p scan.audit(inventory(ARGV.last), facts)
end
