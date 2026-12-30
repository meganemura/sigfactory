# frozen_string_literal: true

require_relative "chain_providers"
require_relative "macro_sources"

module Chain
  class OriginalProviders < ChainProviders
    include MacroSources

    def locate(key,info)
      body = super
      if !body && named_declaration(key.first.delete_prefix("::"),key[1],info,key.last)
        events[@current] << :named_declaration
      end
      body
    end

    # A pinned declaration can identify a provider, never its value.
    def bound(node,host,eigen)
      state = catch(:stop) { super }
      return state if Array===state
      throw :stop,state unless state==:pin && !@demand
      owner,side,info = lookup(host,eigen,node.name.to_s)
      token = named_declaration(owner,side,info,node.name.to_s)
      throw :stop,state unless token
      @needs.merge(%i[original_identity external_coverage fixed_definitions chain_provider])
      events[@current] << :named_provider
      [Slot.new(token)]
    end

    def named_declaration(owner,side,info,name)
      return unless Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/gems/")
      pin = @pins.pinned_source(info.first)
      return unless Array===pin
      index = @coordinates[pin.last] ||= ResponseRoute.nodes(Prism.parse_file(pin.last).value).group_by { |n| n.location.start_line }
      row = index.fetch(info[1],[])
      return unless row.grep(Prism::DefNode).empty?
      calls = row.grep(Prism::CallNode)
      return unless calls.one?
      macro = calls.first
      return if macro.receiver || macro.block || !%i[attr_reader attr_accessor delegate].include?(macro.name)
      args = (macro.arguments&.arguments || []).dup
      if macro.name==:delegate
        opts = args.pop
        return unless Prism::KeywordHashNode===opts && opts.elements.one?
        to = opts.elements.first
        return unless Prism::AssocNode===to && Prism::SymbolNode===to.key && to.key.unescaped=="to" && Prism::SymbolNode===to.value
      end
      return unless args.all? { |n| Prism::SymbolNode===n } && args.one? { |n| n.unescaped==name }
      "external:"+JSON.generate([["::#{owner}",side,name],nil])
    end

    def original_body(owner,side,info)
      path,line,name = info
      return unless String===path && Integer===line && String===name
      file = if path.start_with?("/runbox/app/app/")
               candidate = File.join(@root,path.delete_prefix("/runbox/app/"))
               candidate if @files.key?(candidate)
             elsif path.start_with?("/runbox/gems/")
               pair = @pins.pinned_source(path)
               pair.last if Array===pair
             end
      return unless file
      rows = bodies(file).select { |k,d| k==["::#{owner}",side,name] && d.location.start_line==line }
      return unless rows.one?
      index = @coordinates[file] ||= ResponseRoute.nodes(Prism.parse_file(file).value).group_by { |n| n.location.start_line }
      row = index.fetch(line,[])
      return unless row.grep(Prism::DefNode).one?
      return if row.grep(Prism::CallNode).any? { |c| %i[define_method define_singleton_method alias_method].include?(c.name) }
      rows.first.last
    end

    def invoke(host,eigen,node,depth)
      owner,side,info = lookup(host,eigen,node.name.to_s)
      if Array===info && info[2]!=node.name.to_s
        events[@current] << :alias_candidate
        name = info[2]
        throw :stop,:identity unless String===name && lookup(host,eigen,name)==[owner,side,info]
        body = original_body(owner,side,info)
        throw :stop,:identity unless body
        throw :stop,:reflective if ResponseRoute.nodes(body).any? do |part|
          %i[super_node forwarding_super_node].include?(part.type) ||
            (Prism::CallNode===part && (Requirements::REFLECTION.include?(part.name) ||
              %i[__callee__ __method__ caller caller_locations].include?(part.name)))
        end
        throw :stop,:dynamic if node.block || node.attribute_write? ||
          [node.name,name.to_sym].any? { |m| Requirements::REFLECTION.include?(m) || %i[method_missing send __send__ public_send new initialize].include?(m) }
        events[@current] << :alias_verified
        @needs.merge(%i[original_identity fixed_definitions chain_provider])
        copy = node.copy(name:name.to_sym)
        previous = @demand
        begin
          @demand = copy if previous.equal?(node)
          return super(host,eigen,copy,depth)
        ensure
          @demand = previous
        end
      end
      result = super
      @needs << :chain_provider if @needs.include?(:macro_source)
      result
    end
  end
end
