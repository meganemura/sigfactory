# frozen_string_literal: true

require_relative "destination_obligations"
require_relative "nominal_contracts"

module Chain
  class LibraryObligations < DestinationObligations
    def initialize(table,late,pins)
      super(table,late)
      @pins = pins
    end

    def collect
      terms = super
      throw :stop,:no_contract unless @needs.include?(:rbs)
      @needs.delete(:destination_obligation)
      @needs << :library_obligation
      terms
    end

    def from_method(call)
      product = super
      return product if product
      destinations(call,true).flat_map do |type|
        name = type.delete_prefix("::")
        return unless @modules.dig(name,"class") && !@hosts[name].empty?
        @hosts[name].map { |host| [host,false] }
      end.uniq
    end

    def seed(leaf,key,receiver:false)
      type = super
      if type && Prism::CallNode===leaf && leaf.name==:new
        @fees[dispatch_token(leaf)] = [:constructor]
      end
      type
    end

    def shape(call)
      args = (call.arguments&.arguments || []).dup
      keys = []
      if Prism::KeywordHashNode===args.last
        args.pop.elements.each do |pair|
          throw :stop,:keywords unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
          keys << pair.key.unescaped.to_sym
        end
      end
      throw :stop,:keywords unless keys.uniq==keys
      throw :stop,:spread if args.any? { |arg| %i[splat_node forwarding_arguments_node keyword_hash_node].include?(arg.type) }
      [args.size,keys]
    end

    def destinations(call,inner=false)
      throw :stop,:shape if call.block || call.attribute_write? || call.safe_navigation? ||
        Requirements::REFLECTION.include?(call.name) ||
        %i[send public_send __send__ method_missing initialize new].include?(call.name)
      count,keys = shape(call)
      hosts = if call.receiver
                receivers(call.receiver)
              else
                name = @key.first.delete_prefix("::")
                @hosts[@key[1] ? "<#{name}>" : name].map { |host| [host,@key[1]] }
              end
      throw :stop,:receiver if !hosts || hosts.empty?
      signatures = Set.new
      name = call.name.to_s
      values = hosts.flat_map do |host,eigen|
        owner,side,info = lookup(host,eigen,name)
        throw :stop,:lookup unless owner
        resolve = ->(pins) do
          pins.resolve(owner,side,name,count,keywords:keys,receiver:eigen ? nil : "::#{host}",
            intermediate:inner ? :dispatch : false)
        end
        result = if info==0
                   resolve.call(@pins)
                 elsif Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/gems/")
                   @pins.gem_contract(info.first,owner,side,name,&resolve)
                 else
                   throw :stop,:unverified
                 end
        throw :stop,result if Symbol===result
        throw :stop,:signature unless Array===result
        types,used = result
        throw :stop,:incomplete if types.empty? || used.empty? || types.any? { |t|
          !Graph.exact?(t) && !(inner && %w[::Array ::Hash ::Set].include?(t))
        }
        signatures.merge(used)
        types.to_a
      end
      @fees[dispatch_token(call)] = signatures.to_a
      @needs << :rbs
      values.uniq
    end
  end
end
