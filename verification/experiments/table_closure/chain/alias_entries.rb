# frozen_string_literal: true

require_relative "rest_elements"

module Chain
  class AliasEntries < RestElements
    attr_reader :attempts

    def skip_entry?(id) = !cohort.include?(id)

    def prepare_actuals(extra)
      super
      @attempts = Hash.new { |h,k| h[k]=[] }
      @aliases = Hash.new { |h,k| h[k]=Set.new }
      @modules.each_value do |info|
        %w[methods own].each do |table|
          info.fetch(table,{}).each do |label,entry|
            next unless Array===entry && entry[2]!=label && entry.first.to_s.start_with?("/runbox/app/")
            @aliases[entry] << label
          end
        end
      end
    end

    def possible_calls(key,params)
      regular = super
      body = defs.fetch(key).first
      line = body.location.start_line
      _,path,start = @locations.find { |limit,*| limit>=line }
      return regular unless path
      info = ["/runbox/app#{path}",line-start,key.last]
      names = @aliases[info]
      return regular if names.empty?
      attempts[key] << :aliased
      owner = key.first.delete_prefix("::")
      throw :blocked,:replaced unless lookup(owner,key[1],key.last)==[owner,key[1],info]
      @original_entry = info
      # A registration is not an invocation. Ignore only a declaration
      # naming this exact pair. Keep computed and indirect uses unresolved.
      regular = regular.reject do |kind,call|
        next false unless lookup(owner,true,"alias_method")==["Module",false,0] && !@contexts.key?(call) && kind==:registration && call.name==:alias_method && !call.receiver && !call.block
        args = call.arguments&.arguments
        args&.size==2 && args.all? { |n| Prism::SymbolNode===n } &&
          names.include?(args.first.unescaped) && args.last.unescaped==key.last
      end
      additional = @sites.filter_map do |call|
        if names.include?(call.name.to_s)
          attempts[key] << :alias_call
          [:name,call]
        elsif %i[send public_send __send__ method public_method].include?(call.name)
          arg = call.arguments&.arguments&.first
          [:indirect,call] if (Prism::SymbolNode===arg || Prism::StringNode===arg) && names.include?(arg.unescaped)
        end
      end
      regular + additional
    end

    def route(call,key,edges)
      return super if call.name.to_s==key.last
      scope = @contexts[call]
      throw :blocked,:unobserved unless scope
      hosts,side = receiver_set(call,scope,edges)
      throw :blocked,:no_host if hosts.empty?
      owner = key.first.delete_prefix("::")
      hits = hosts.map do |host|
        entry = lookup(host,side,call.name.to_s)
        throw :blocked,:unresolved unless entry
        next false unless entry.last==@original_entry
        chain = @modules.dig(host,side ? "itself" : "objects")
        throw :blocked,:owner unless chain&.include?(key[1] ? "<#{owner}>" : owner)
        true
      end
      return :elsewhere unless hits.any?
      @evidence << :alias_entry
      attempts[key] << :verified
      hits.all? ? :here : :mixed
    end

    def collect(id)
      result = super
      throw :blocked,:unused unless @evidence.include?(:alias_entry)
      result
    end
  end
end
