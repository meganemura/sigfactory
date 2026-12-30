# frozen_string_literal: true

require_relative "shared_providers"

module Chain
  # Charge one universal normal-result bound per implementation. A break
  # exits the call without a normal method return and belongs to its caller.
  class SelfProviders < SharedProviders
    def eligible?(id)
      super
      cohort.include?(id)
    end

    def required_evidence = :self_provider

    def send_result(node,ctx)
      return super if @demand || (node.receiver && !node.receiver.is_a?(Prism::SelfNode)) ||
        node.attribute_write? || node.safe_navigation? || NONLOCAL.include?(node.name) ||
        Requirements::REFLECTION.include?(node.name) ||
        %i[send public_send __send__ method_missing initialize new].include?(node.name)
      _,host,eigen = ctx
      events[@current] << :self_attempt
      owner,side,info = lookup(host,eigen,node.name.to_s)
      throw :stop,:unresolved unless owner
      jumps = []
      if node.block
        check_block(node.block)
        parts = ResponseRoute.nodes(node.block)
        throw :stop,:escape if parts.grep(Prism::BlockNode).size!=1 ||
          parts.any? { |n| %i[return_node lambda_node redo_node retry_node].include?(n.type) }
        jumps = parts.grep(Prism::BreakNode).flat_map { |b| scalar_jump(b) }
      end
      key = ["::#{owner}",side,node.name.to_s]
      if info==0
        events[@current] << :native_self
      elsif Array===info && info[2]==key.last && String===info.first
        if info.first.start_with?("/runbox/app/app/")
          id = method_id(key)
          return super unless @model.prices[id]==:slot && id!=@current
          recover_app(key,info)
          rows = @targets.fetch(id,[])
          throw :stop,:identity unless rows.one? && rows.first.last==info.first &&
            rows.first[1].location.start_line==info[1]
          events[@current] << :app_self
        elsif info.first.start_with?("/runbox/gems/")
          pin = @pins.pinned_source(info.first)
          throw :stop,:pin unless Array===pin
          index = @coordinates[pin.last] ||= ResponseRoute.nodes(Prism.parse_file(pin.last).value).group_by { |n| n.location.start_line }
          row = index.fetch(info[1],[])
          defs = row.grep(Prism::DefNode)
          throw :stop,:generated unless defs.one? && defs.first.name==node.name &&
            row.grep(Prism::CallNode).none? { |n| %i[define_method define_singleton_method alias_method].include?(n.name) }
          events[@current] << :gem_self
        else
          throw :stop,:outside
        end
      else
        throw :stop,:identity
      end
      unless id
        id = "external:"+JSON.generate([key,nil])
        throw :stop,:collision if @model.prices.key?(id) && @model.prices[id]!=:external
        @needs << :external_coverage
      end
      @needs.merge(%i[self_provider universal_return fixed_definitions])
      [Slot.new(id)] + jumps
    end
  end
end
