# frozen_string_literal: true

require_relative "controller_entries"

module Chain
  module ReceiverBuilders
    attr_reader :builder_sites

    # The caller already checked the pinned definition, its shape,
    # control flow, and all explicit returns. Only match the literal
    # self.class.new(...) exit, never a class read on external data.
    def literal_exits(node,receiver = nil,locals = nil,&nested)
      if nested && Prism::CallNode === node && node.name == :new &&
          !node.block && !node.safe_navigation? && Graph.exact?(receiver) && receiver.start_with?("::")
        query = node.receiver
        if Prism::CallNode === query && query.name == :class && Prism::SelfNode === query.receiver &&
            !query.block && !query.arguments && !query.safe_navigation?
          name = receiver.delete_prefix("::")
          if @modules.dig(name,"class") && lookup(name,false,"class") == ["Kernel",false,0] &&
              lookup(name,true,"new") == ["Class",false,0]
            (@builder_sites ||= Set.new) << [receiver,node.location.start_offset,node.slice]
            return [receiver]
          end
        end
      end
      super
    end
  end

  class BuilderArguments < EarlyArguments
    include ReceiverBuilders
  end

  class BuilderEntries < ControllerEntries
    include ReceiverBuilders
  end
end
