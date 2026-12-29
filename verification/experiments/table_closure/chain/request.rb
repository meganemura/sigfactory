# frozen_string_literal: true

require_relative "params"

module Chain
  class Request < Params
    DIGESTS = %w[
      4b0cdf4021707ea1d4e92be08249311be754f5bf7cc053bb0b9ad586689bbce1
      f0cd63be802d2c9cf2b5e32ebb24e3cd5027b1c7a8c373df145f59f62c4011f6
    ].freeze
    HEADERS = %w[parameters request_parameters query_parameters path_parameters].map do |part|
      "action_dispatch.request.#{part}"
    end.freeze

    def build
      @keys = []
      super
    end

    def edge(target, kind, key, expr, requires = [])
      n = @entries.size
      result = super
      if expr.is_a?(Prism::CallNode) && expr.name == :permit && @entries.size == n + 1 && @entries.last.last
        @keys << [@entries.last.first, expr.receiver.arguments.arguments.first.unescaped]
      end
      result
    end

    def inventory(tree)
      used = Unions.new(self).rows.values.reduce(Set.new) { |set, (keys, _)| set | keys }
      keys = @keys.filter_map { |id, name| name if used.include?(id) }
      markers = ResponseRoute.nodes(tree).filter_map do |node|
        case node
        when Prism::StringNode, Prism::SymbolNode
          :header if HEADERS.include?(node.unescaped)
        when Prism::CallNode
          case node.name
          when :path_parameters=, :request_parameters=, :parameter_parsers= then :writer
          when :set_header, :delete_header then :header_call
          when :[]=, :merge!, :update, :replace, :store, :delete, :clear
            :params_call if plain?(node.receiver, :params)
          end
        end
      end
      { reads: keys.size, distinct: keys.uniq.size, frequencies: keys.tally.values.tally, markers: markers.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, source = ARGV
  raise "Unrecognized request source" unless Chain::Request::DIGESTS.include?(Digest::SHA256.file(source).hexdigest)
  tree = Prism.parse(Input.read(root)).value
  scan = Chain::Request.new(:origin).initialize_mode([:branch, :short_circuit])
  scan.scan(tree)
  scan.build
  p scan.inventory(tree)
end
