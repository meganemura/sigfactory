# frozen_string_literal: true

require_relative "chain_results"

module Chain
  # Project the product's container invariant at the read, without
  # assuming a particular allocation, length, key set or Hash default.
  class IndexResults < ChainResults
    def self.read?(n)
      Prism::CallNode===n && %i[[] fetch dig].include?(n.name)
    end

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? do |_,body,_|
        ResponseRoute.nodes(body).any? { |n| self.class.read?(n) }
      end
    end

    def required_evidence = :index_projection

    module Transfer
      def opaque_source?(id)
        return true if @indexing && id!=@current && @model.seeds[id] && !Graph.exact?(@model.seeds[id])
        super
      end

      def container_terms(node,ctx)
        previous = @indexing
        @indexing = true
        value(node,ctx)
      ensure
        @indexing = previous
      end

      def project_type(type,keys,msg,safe)
        case type
        when RBS::Types::Union
          return type.types.flat_map { |arm| project_type(arm,keys,msg,safe) }
        when RBS::Types::Optional
          throw :stop,:nullable_receiver unless keys.empty? || safe
          return ["nil"]+project_type(type.type,keys,msg,safe)
        when RBS::Types::Bases::Nil
          return ["nil"] if keys.empty? || safe
        end
        if keys.empty?
          throw :stop,:unknown_element unless Graph.exact?(type.to_s)
          return [type.to_s]
        end
        case type
        when RBS::Types::Tuple
          host = "Array"
          elements = [type.types.fetch(keys.first.value,nil)].compact if Prism::IntegerNode===keys.first
        when RBS::Types::ClassInstance
          host = type.name.to_s.delete_prefix("::")
          elements = [type.args.last] if {"Array"=>1,"Hash"=>2}[host]==type.args.length
        end
        throw :stop,:container unless elements
        if host=="Array"
          throw :stop,:slice unless Prism::IntegerNode===keys.first
        elsif msg!=:fetch
          throw :stop,:unknown_default
        end
        hosts = @hosts.fetch(host,[])
        unless hosts.include?(host) && hosts.all? { |h| lookup(h,false,msg.to_s)==[host,false,0] }
          throw :stop,:index_override
        end
        throw :stop,:missing_tuple if elements.empty? && msg==:fetch
        out = elements.flat_map { |e| project_type(e,keys.drop(1),msg,true) }
        out << "nil" unless msg==:fetch
        out
      end

      def send_result(node,ctx)
        return super unless IndexResults.read?(node) && node.receiver
        events[@current] << :index_read
        args = node.arguments&.arguments || []
        throw :stop,:index_shape if node.block || args.empty? || !args.all? { |a| NominalSeeds::LITERALS.key?(a.type) }
        default = args.last if node.name==:fetch && args.length==2
        keys = default ? args.take(1) : args
        throw :stop,:index_arity unless node.name==:dig || keys.one?
        terms = container_terms(node.receiver,ctx)
        throw :stop,:empty_receiver if terms.empty?
        out = terms.flat_map do |term|
          next ["nil"] if term=="nil" && node.safe_navigation?
          throw :stop,:no_container_seed unless OpaqueResults::Slot===term && (raw = @model.seeds[term.id])
          @sources << term.id
          type = RBS::Parser.parse_type(raw,require_eof:true)
          project_type(type,keys,node.name,node.safe_navigation?)
        end
        out << NominalSeeds::LITERALS.fetch(default.type) if default
        @needs.merge(%i[fixed_definitions index_projection])
        out.uniq
      rescue RBS::ParsingError
        throw :stop,:invalid_type
      end
    end
    include Transfer
  end
end
