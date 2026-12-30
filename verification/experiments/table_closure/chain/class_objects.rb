# frozen_string_literal: true

require_relative "contract_completion"

module Chain
  class ClassObjects < ContractCompletion
    def required_evidence = :class_object
    def completion_evidence = :singleton_dispatch

    def class_name(type)
      return unless String===type
      name = type[/\Asingleton\(::([A-Z]\w*(?:::[A-Z]\w*)*)\)\z/,1]
      return unless name && @constants.include?(name) && !@pending.include?(name)
      return if name.split("::").any? { |part| @unstable.include?(part) }
      name if @modules.dig(name,"class") && @modules.dig(name,"itself")&.include?("<#{name}>")
    end

    def intermediate_head?(type) = super || class_name(type)

    def heads(type)
      names = @pins.dispatch_members(RBS::Parser.parse_type(type,require_eof:true)).uniq
      throw :stop,:unknown_arm unless names.any? && names.all? { |t| Graph.exact?(t) || intermediate_head?(t) }
      names
    rescue RBS::ParsingError
      throw :stop,:invalid_type
    end

    def value(node,ctx)
      if @demand && (Prism::ConstantReadNode===node || Prism::ConstantPathNode===node)
        events[@current] << :factory_constant
        type = seed(node,ctx.first)
        throw :stop,:class_identity unless class_name(type)
        @needs << :constant_identity
        return [type]
      end
      if @demand && ctx[2] && Prism::SelfNode===node
        type = "singleton(::#{ctx[1]})"
        throw :stop,:class_identity unless class_name(type)
        return [type]
      end
      super
    end

    def dispatch_term(type,node,depth)
      name = class_name(type)
      return super unless name
      # A singleton contract can include subclass objects. Never use
      # the instance ancestry to resolve a message on the class.
      hosts = @modules.filter_map do |h,info|
        h if info["class"] && info.fetch("itself",[]).include?("<#{name}>")
      end
      throw :stop,:host unless hosts.include?(name)
      events[@current] << :singleton_attempt
      @needs.merge(%i[class_object singleton_dispatch host_coverage fixed_definitions])
      hosts.flat_map { |h| invoke(h,true,node,depth) }
    end
  end
end
