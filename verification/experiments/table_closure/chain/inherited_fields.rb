# frozen_string_literal: true

require_relative "initialized_fields"

module Chain
  class InheritedFields < FieldArguments
    attr_accessor :inherited_macro_trial
    attr_reader :inherited_uses

    def inherited_field(type,message)
      return unless type.start_with?("::")
      name = type.delete_prefix("::")
      return unless @modules.dig(name,"class")
      owner,eigen,info = lookup(name,false,message)
      return unless owner && owner != name && !eigen && Array === info && info[2] == message
      if reader_fields.key?([owner,message])
        return [:macro,"v:#{type}@#{message}"]
      end
      candidates = defs.fetch(["::#{owner}",false,message],[])
      return unless candidates.one?
      d = candidates.first
      return if d.parameters || !d.body.is_a?(Prism::StatementsNode) || !d.body.body.one?
      read = d.body.body.first
      return unless Prism::InstanceVariableReadNode === read
      line = d.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      return unless file && info == ["/runbox/app#{file}",line-start,message]
      [:explicit,"v:#{type}#{read.name}"]
    end

    def dispatch(type,call)
      return super if call.arguments || call.block || call.attribute_write? || call.name == :method_missing
      route = inherited_field(type,call.name.to_s)
      return super unless route
      kind,id = route
      throw :unknown if @key.last == "initialize" || @dynamic.include?(type)
      throw :unknown unless initial_fields&.key?(id)
      if kind == :macro
        throw :unknown unless inherited_macro_trial
        @needs << :standard_reader_at_load
      end
      values = fetch_types(id)
      @needs.merge(%i[fixed_definitions body_identity after_initialization all_stores field_identity])
      (@inherited_uses ||= Set.new) << [kind,id,call.location.start_offset]
      values
    end

    def potential_readers
      initial_fields.keys.filter_map do |id|
        next unless facts.key?(id)
        type,message = id.delete_prefix("v:").split("@",2)
        route = inherited_field(type,message)
        route.first if route && route.last == id
      end.tally
    end
  end
end
